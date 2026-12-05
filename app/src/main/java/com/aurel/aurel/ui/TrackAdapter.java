package com.aurel.aurel.ui;
import android.content.Context;
import android.graphics.Typeface;
import android.view.View;
import android.view.ViewGroup;
import android.widget.BaseAdapter;
import android.widget.LinearLayout;
import android.widget.TextView;
import com.aurel.aurel.data.MusicTrack;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.TimeUnit;
public final class TrackAdapter extends BaseAdapter {
 private final Context context; private final List<MusicTrack> tracks;
 public TrackAdapter(Context c,List<MusicTrack> t){context=c;tracks=t;}
 @Override public int getCount(){return tracks.size();}
 @Override public MusicTrack getItem(int p){return tracks.get(p);}
 @Override public long getItemId(int p){return getItem(p).id;}
 @Override public View getView(int p,View old,ViewGroup parent){
  LinearLayout row=old instanceof LinearLayout?(LinearLayout)old:new LinearLayout(context);
  row.setOrientation(1);row.setPadding(dp(14),dp(12),dp(14),dp(12));row.removeAllViews();
  MusicTrack t=getItem(p);TextView title=new TextView(context);title.setText(t.title);title.setTextColor(0xFFF0EDE7);
  title.setTextSize(15);title.setTypeface(Typeface.DEFAULT,Typeface.BOLD);title.setMaxLines(1);row.addView(title);
  long sec=TimeUnit.MILLISECONDS.toSeconds(t.durationMs);TextView meta=new TextView(context);
  meta.setText(t.artist+"  •  "+t.album+"  •  "+String.format(Locale.ROOT,"%d:%02d",sec/60,sec%60));
  meta.setTextColor(0xFF969188);meta.setTextSize(11);meta.setMaxLines(1);
  LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(-1,-2);lp.topMargin=dp(5);row.addView(meta,lp);return row;
 }
 private int dp(float v){return (int)(v*context.getResources().getDisplayMetrics().density+.5f);}
}