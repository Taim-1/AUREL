package com.aurel.aurel.lyrics;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
public final class LrcParser {
 private static final Pattern TIME=Pattern.compile("\\[(\\d{1,2}):(\\d{2})(?:[.:](\\d{1,3}))?\\]");
 private LrcParser(){}
 public static final class Line {public final long timeMs;public final String text;Line(long t,String s){timeMs=t;text=s;}}
 public static List<Line> parse(String source){
  List<Line> out=new ArrayList<>();if(source==null||source.isEmpty())return out;
  for(String raw:source.split("\\r?\\n")){Matcher m=TIME.matcher(raw);List<Long> stamps=new ArrayList<>();
   while(m.find()){int min=Integer.parseInt(m.group(1)),sec=Integer.parseInt(m.group(2));if(sec>59)continue;
    String f=m.group(3);int ms=f==null?0:Integer.parseInt((f+"00").substring(0,3));stamps.add((min*60L+sec)*1000L+ms);}
   if(stamps.isEmpty())continue;String lyric=TIME.matcher(raw).replaceAll("").trim();for(Long t:stamps)out.add(new Line(t,lyric));
  }
  Collections.sort(out,Comparator.comparingLong(line->line.timeMs));return Collections.unmodifiableList(out);
 }
 public static int activeLine(List<Line> lines,long positionMs){int low=0,high=lines.size()-1,answer=-1;
  while(low<=high){int mid=low+((high-low)>>>1);if(lines.get(mid).timeMs<=positionMs){answer=mid;low=mid+1;}else high=mid-1;}return answer;}
}