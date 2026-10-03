package top.mynora.noramusic;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertThrows;

import java.util.Base64;
import org.jaudiotagger.tag.FieldKey;
import org.jaudiotagger.tag.Tag;
import org.jaudiotagger.tag.flac.FlacTag;
import org.jaudiotagger.tag.id3.ID3v24Tag;
import org.jaudiotagger.tag.images.AndroidArtwork;
import org.jaudiotagger.tag.mp4.Mp4Tag;
import org.junit.Test;

public class DownloadArtworkWriterTest {
    private static final byte[] COVER = Base64.getDecoder().decode(
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a5XcAAAAASUVORK5CYII=");

    @Test
    public void flacCoverAndLyricsReplaceCachedMetadata() throws Exception {
        FlacTag tag = new FlacTag();
        tag.setField(tag.createArtworkField(new byte[] {1}, 3, "image/jpeg", "", 100, 100, 0, 0));
        tag.setField(FieldKey.LYRICS, "[00:01.00]Downloaded lyrics");

        DownloadArtworkWriter.write(tag, COVER, "image/png", 1000, 1000);

        assertArrayEquals(COVER, tag.getFirstArtwork().getBinaryData());
        assertEquals(1000, tag.getImages().get(0).getWidth());
        assertEquals(1000, tag.getImages().get(0).getHeight());
        assertEquals(1, tag.getImages().size());
        assertEquals("[00:01.00]Downloaded lyrics", tag.getFirst(FieldKey.LYRICS));
    }

    @Test
    public void mp3AndM4aKeepEmbeddedCoverAndLyrics() throws Exception {
        for (Tag tag : new Tag[] {new ID3v24Tag(), new Mp4Tag()}) {
            DownloadArtworkWriter.write(tag, new byte[] {1}, "image/jpeg", 100, 100);
            tag.setField(FieldKey.LYRICS, "[00:01.00]Downloaded lyrics");
            DownloadArtworkWriter.write(tag, COVER, "image/png", 1, 1);
            assertArrayEquals(COVER, tag.getFirstArtwork().getBinaryData());
            assertEquals("[00:01.00]Downloaded lyrics", tag.getFirst(FieldKey.LYRICS));
        }
    }

    @Test
    public void invalidCoverDoesNotReplaceExistingArtwork() throws Exception {
        FlacTag tag = new FlacTag();
        DownloadArtworkWriter.write(tag, COVER, "image/png", 1, 1);

        assertThrows(IllegalArgumentException.class,
                () -> DownloadArtworkWriter.write(tag, new byte[] {2}, "image/png", -1, -1));

        assertArrayEquals(COVER, tag.getFirstArtwork().getBinaryData());
    }

    @Test
    public void legacyFlacArtworkPathIsUnsupportedOnAndroid() {
        AndroidArtwork artwork = new AndroidArtwork();
        artwork.setBinaryData(COVER);
        artwork.setMimeType("image/png");
        artwork.setPictureType(3);

        assertThrows(UnsupportedOperationException.class,
                () -> new FlacTag().setField(artwork));
    }
}
