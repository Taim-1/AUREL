package com.aurel.aurel;
import android.Manifest;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Bundle;
import android.view.Gravity;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.TextView;
import android.widget.Toast;
import androidx.annotation.NonNull;
import androidx.appcompat.app.AppCompatActivity;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;
import com.aurel.aurel.data.MusicRepository;
import com.aurel.aurel.data.MusicTrack;
import com.aurel.aurel.playback.PlaybackService;
import com.aurel.aurel.ui.TrackAdapter;
import java.util.ArrayList;
import java.util.List;
public final class MainActivity extends AppCompatActivity {
 private static final int REQUEST_AUDIO=410; private TrackAdapter adapter; private final List<MusicTrack> tracks=new ArrayList<>();
 @Override protected void onCreate(Bundle state) {
  super.onCreate(state); LinearLayout root=new LinearLayout(this); root.setOrientation(1);
  root.setPadding(dp(22),dp(28),dp(22),dp(10)); root.setBackgroundColor(0xFF090A0C);
  TextView brand=label("AUREL",30,0xFFE0C58A,true); brand.setLetterSpacing(.18f); root.addView(brand);
  TextView tagline=label("FEEL THE MUSIC",10,0xFF8F8A80,false); tagline.setLetterSpacing(.24f); root.addView(tagline);
  TextView heading=label("YOUR LIBRARY",12,0xFFE0C58A,true); LinearLayout.LayoutParams hp=new LinearLayout.LayoutParams(-2,-2);
  hp.topMargin=dp(28); hp.bottomMargin=dp(10); root.addView(heading,hp);
  ListView list=new ListView(this); list.setDivider(null); list.setBackgroundColor(0xFF090A0C);
  adapter=new TrackAdapter(this,tracks); list.setAdapter(adapter);
  list.setOnItemClickListener((p,v,pos,id)->play(tracks.get(pos))); root.addView(list,new LinearLayout.LayoutParams(-1,0,1));
  TextView foot=label("OFFLINE MUSIC  •  CHAMPAGNE EDITION",9,0xFF716D65,false); foot.setGravity(Gravity.CENTER);
  root.addView(foot,new LinearLayout.LayoutParams(-1,dp(36))); setContentView(root);
  if(hasPermission())loadLibrary();else requestPermission();
 }
 private void loadLibrary(){tracks.clear();tracks.addAll(new MusicRepository(this).loadMusic());adapter.notifyDataSetChanged();
  if(tracks.isEmpty())Toast.makeText(this,"No music found on this device.",Toast.LENGTH_LONG).show();}
 private void play(MusicTrack t){Intent i=new Intent(this,PlaybackService.class);i.setAction(PlaybackService.ACTION_PLAY);i.setData(t.uri);ContextCompat.startForegroundService(this,i);}
 private String permission(){return Build.VERSION.SDK_INT>=33?Manifest.permission.READ_MEDIA_AUDIO:Manifest.permission.READ_EXTERNAL_STORAGE;}
 private boolean hasPermission(){return ContextCompat.checkSelfPermission(this,permission())==PackageManager.PERMISSION_GRANTED;}
 private void requestPermission(){ActivityCompat.requestPermissions(this,new String[]{permission()},REQUEST_AUDIO);}
 @Override public void onRequestPermissionsResult(int code,@NonNull String[] p,@NonNull int[] r){super.onRequestPermissionsResult(code,p,r);
  if(code==REQUEST_AUDIO&&r.length>0&&r[0]==PackageManager.PERMISSION_GRANTED)loadLibrary();
  else Toast.makeText(this,"Music permission is required for the local library.",Toast.LENGTH_LONG).show();}
 private TextView label(String s,float size,int color,boolean bold){TextView v=new TextView(this);v.setText(s);v.setTextSize(size);v.setTextColor(color);
  if(bold)v.setTypeface(android.graphics.Typeface.DEFAULT,android.graphics.Typeface.BOLD);return v;}
 private int dp(float v){return (int)(v*getResources().getDisplayMetrics().density+.5f);}
}