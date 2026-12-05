package com.aurel.aurel.playback;
import android.content.Intent;
import android.net.Uri;
import androidx.annotation.Nullable;
import androidx.media3.common.MediaItem;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.session.MediaSession;
import androidx.media3.session.MediaSessionService;
public final class PlaybackService extends MediaSessionService {
 public static final String ACTION_PLAY="com.aurel.aurel.action.PLAY";
 private ExoPlayer player; private MediaSession session;
 @Override public void onCreate(){super.onCreate();player=new ExoPlayer.Builder(this).build();session=new MediaSession.Builder(this,player).build();}
 @Override public int onStartCommand(Intent intent,int flags,int startId){
  if(intent!=null&&ACTION_PLAY.equals(intent.getAction())){Uri uri=intent.getData();
   if(uri!=null&&player!=null){player.setMediaItem(MediaItem.fromUri(uri));player.prepare();player.play();}}
  return super.onStartCommand(intent,flags,startId);
 }
 @Nullable @Override public MediaSession onGetSession(MediaSession.ControllerInfo info){return session;}
 @Override public void onDestroy(){if(session!=null)session.release();if(player!=null)player.release();super.onDestroy();}
}