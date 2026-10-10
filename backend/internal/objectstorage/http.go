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

// providerError 是对象存储供应商错误响应的 XML 载荷（Code/Message/RequestId）。
type providerError struct {
	Code      string `xml:"Code"`
	Message   string `xml:"Message"`
	RequestID string `xml:"RequestId"`
}

// responseError 将非 2xx 响应转换为带供应商错误码和 RequestId 的错误，
// 响应体解析失败时退化为仅含 HTTP 状态的错误。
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

// do 以 ctx 为上下文发送请求，请求为空时直接报错。
func do(ctx context.Context, client *http.Client, req *http.Request) (*http.Response, error) {
	if req == nil {
		return nil, errors.New("nil request")
	}
	return client.Do(req.WithContext(ctx))
}

// readHead 解析 Head 类响应：404 映射为 ErrNotFound，其余非 2xx 转供应商错误；
// 成功时提取 ETag、Content-Length 以及阿里/腾讯两种自定义元数据头中的 SHA-256。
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

// bodyHash 将读取器整体读入内存（上限 256 MiB，与更新资产限制一致），
// 返回可重复使用的字节流、实际大小和 SHA-256 十六进制摘要，用于上传前校验。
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
