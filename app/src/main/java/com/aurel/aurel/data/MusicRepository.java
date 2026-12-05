package com.aurel.aurel.data;
import android.content.ContentResolver;
import android.content.Context;
import android.database.Cursor;
import android.net.Uri;
import android.provider.MediaStore;
import java.util.ArrayList;
import java.util.List;
public final class MusicRepository {
 private final ContentResolver resolver;
 public MusicRepository(Context c) { resolver=c.getContentResolver(); }
 public List<MusicTrack> loadMusic() {
  List<MusicTrack> out=new ArrayList<>(); Uri collection=MediaStore.Audio.Media.EXTERNAL_CONTENT_URI;
  String[] cols={MediaStore.Audio.Media._ID,MediaStore.Audio.Media.TITLE,MediaStore.Audio.Media.ARTIST,MediaStore.Audio.Media.ALBUM,MediaStore.Audio.Media.DURATION};
  String where=MediaStore.Audio.Media.IS_MUSIC+" != 0 AND "+MediaStore.Audio.Media.DURATION+" > 0";
  try(Cursor c=resolver.query(collection,cols,where,null,MediaStore.Audio.Media.TITLE+" COLLATE NOCASE ASC")) {
   if(c==null)return out;
   int id=c.getColumnIndexOrThrow(MediaStore.Audio.Media._ID),t=c.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE);
   int a=c.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST),al=c.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM);
   int d=c.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION);
   while(c.moveToNext()) { long key=c.getLong(id); Uri item=Uri.withAppendedPath(collection,Long.toString(key));
    out.add(new MusicTrack(key,item,c.getString(t),c.getString(a),c.getString(al),c.getLong(d))); }
  } catch(SecurityException ignored) { /* Permission revoked during scan. */ }
    catch(RuntimeException ignored) { /* Skip malformed provider data safely. */ }
  return out;
 }
}