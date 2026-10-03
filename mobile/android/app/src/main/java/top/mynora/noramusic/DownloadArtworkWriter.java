package top.mynora.noramusic;

import org.jaudiotagger.tag.FieldDataInvalidException;
import org.jaudiotagger.tag.Tag;
import org.jaudiotagger.tag.flac.FlacTag;
import org.jaudiotagger.tag.images.AndroidArtwork;

/** Writes cover bytes without invoking desktop image APIs on Android. */
public final class DownloadArtworkWriter {
    private DownloadArtworkWriter() {}

    public static void write(Tag tag, byte[] cover, String mime, int width, int height)
            throws FieldDataInvalidException {
        if (width <= 0 || height <= 0) {
            throw new IllegalArgumentException("Invalid cover dimensions");
        }
        // Cached audio can carry several pictures. Replace them so readback
        // and playback both select the newly downloaded cover.
        tag.deleteArtworkField();
        if (tag instanceof FlacTag) {
            FlacTag flac = (FlacTag) tag;
            // FlacTag.setField(Artwork) invokes setImageFromData(), which
            // AndroidArtwork does not implement. Supply the native bounds.
            tag.setField(flac.createArtworkField(cover, 3, mime, "", width, height, 0, 0));
        } else {
            AndroidArtwork artwork = new AndroidArtwork();
            artwork.setBinaryData(cover);
            artwork.setMimeType(mime);
            artwork.setPictureType(3);
            tag.setField(artwork);
        }
    }
}
