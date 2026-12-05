package com.aurel.aurel.data;
import android.net.Uri;
public final class MusicTrack {
 public final long id,durationMs; public final Uri uri; public final String title,artist,album;
 public MusicTrack(long id,Uri uri,String title,String artist,String album,long durationMs) {
  this.id=id; this.uri=uri; this.title=clean(title,"Unknown track"); this.artist=clean(artist,"Unknown artist");
  this.album=clean(album,"Unknown album"); this.durationMs=Math.max(0,durationMs);
 }
 private static String clean(String s,String fallback) { return s==null||s.trim().isEmpty()?fallback:s.trim(); }
}