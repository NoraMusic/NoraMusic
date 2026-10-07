package objectstorage

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strconv"
	"strings"
)

type providerError struct {
	Code      string `xml:"Code"`
	Message   string `xml:"Message"`
	RequestID string `xml:"RequestId"`
}

func responseError(provider, operation string, resp *http.Response) error {
	defer resp.Body.Close()
	raw, _ := io.ReadAll(io.LimitReader(resp.Body, 64<<10))
	var detail providerError
	_ = xml.Unmarshal(raw, &detail)
	if detail.Code != "" || detail.Message != "" {
		return fmt.Errorf("%s %s failed: %s: %s (requestId=%s)", provider, operation, detail.Code, detail.Message, detail.RequestID)
	}
	return fmt.Errorf("%s %s failed: %s", provider, operation, resp.Status)
}

func do(ctx context.Context, client *http.Client, req *http.Request) (*http.Response, error) {
	if req == nil {
		return nil, errors.New("nil request")
	}
	return client.Do(req.WithContext(ctx))
}

func readHead(resp *http.Response) (Object, error) {
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusNotFound {
		return Object{}, ErrNotFound
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return Object{}, responseError("object storage", "request", resp)
	}
	value := Object{ETag: strings.Trim(resp.Header.Get("ETag"), "\"")}
	if raw := resp.Header.Get("Content-Length"); raw != "" {
		value.Size, _ = strconv.ParseInt(raw, 10, 64)
	}
	value.SHA256 = resp.Header.Get("X-Oss-Meta-Sha256")
	if value.SHA256 == "" {
		value.SHA256 = resp.Header.Get("X-Cos-Meta-Sha256")
	}
	return value, nil
}

func bodyHash(r io.Reader) (io.Reader, int64, string, error) {
	data, err := io.ReadAll(io.LimitReader(r, 256<<20+1))
	if err != nil {
		return nil, 0, "", err
	}
	if len(data) == 0 || len(data) > 256<<20 {
		return nil, 0, "", errors.New("invalid object size")
	}
	sum := sha256.Sum256(data)
	return bytes.NewReader(data), int64(len(data)), hex.EncodeToString(sum[:]), nil
}
