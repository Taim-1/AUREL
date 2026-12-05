package com.aurel.aurel.lyrics;

import org.junit.Test;

import java.util.List;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

public final class LrcParserTest {
    @Test
    public void parsesAndSortsTimestampedLines() {
        List<LrcParser.Line> lines = LrcParser.parse(
                "[00:02.30]Second line\n[00:01.20]First line");

        assertEquals(2, lines.size());
        assertEquals(1200L, lines.get(0).timeMs);
        assertEquals("First line", lines.get(0).text);
        assertEquals(2300L, lines.get(1).timeMs);
    }

    @Test
    public void expandsMultipleTimestampsOnOneLine() {
        List<LrcParser.Line> lines = LrcParser.parse(
                "[00:01.00][00:03.50]Repeated lyric");

        assertEquals(2, lines.size());
        assertEquals(1000L, lines.get(0).timeMs);
        assertEquals(3500L, lines.get(1).timeMs);
        assertEquals("Repeated lyric", lines.get(0).text);
    }

    @Test
    public void ignoresInvalidSecondsAndFindsActiveLine() {
        List<LrcParser.Line> lines = LrcParser.parse(
                "[00:72.10]Invalid\n[00:01.00]One\n[00:02.00]Two");

        assertEquals(2, lines.size());
        assertEquals(-1, LrcParser.activeLine(lines, 999L));
        assertEquals(0, LrcParser.activeLine(lines, 1000L));
        assertEquals(1, LrcParser.activeLine(lines, 2500L));
    }

    @Test
    public void handlesEmptyInput() {
        assertTrue(LrcParser.parse(null).isEmpty());
        assertTrue(LrcParser.parse("").isEmpty());
    }
}
