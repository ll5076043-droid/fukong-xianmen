package com.fukong.xianmen;
import android.app.Activity;
import android.content.Intent;
import android.security.NetworkSecurityPolicy;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import org.json.JSONObject;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

/** Native-only key substitution. GDScript sees status, never stored secrets. */
public final class FukongAI extends GodotPlugin {
 private final AiHttp http = new AiHttp();
 private final KeyVault vault;
 private final Godot godot;
 private final Set<Integer> pending = ConcurrentHashMap.newKeySet();
 public FukongAI(Godot godot) { super(godot); this.godot = godot; vault = new KeyVault(godot.getContext()); }
 @Override public String getPluginName() { return "FukongAI"; }
 @Override public Set<SignalInfo> getPluginSignals() {
  return new HashSet<>(Arrays.asList(new SignalInfo("http_chunk",Integer.class,String.class),new SignalInfo("http_done",Integer.class,Integer.class,String.class,String.class)));
 }
 private static String checkEndpoint(String url) {
  return AiHttp.checkUrl(url, host -> NetworkSecurityPolicy.getInstance().isCleartextTrafficPermitted(host));
 }
 @UsedByGodot public String urlCheck(String url) { String bad=checkEndpoint(url); return bad==null?"":bad; }
 @UsedByGodot public String keyInfo() { return vault.info(); }
 @UsedByGodot public String keySet(String key,String url) {
  String bad=checkEndpoint(url);if(bad!=null)return "error:"+bad;
  return vault.set(key,AiHttp.hostOf(url));
 }
 @UsedByGodot public void keyClear() { for(Integer id:pending)http.cancel(id);vault.clear(); }
 @UsedByGodot public void cancel(int id) { if(pending.contains(id))http.cancel(id); }
 @UsedByGodot public void postStream(int id,String url,String headersJson,String body,int timeout) {
  String bad=checkEndpoint(url);
  if(bad!=null){emitSignal("http_done",id,-4,"",bad);return;}
  if(!pending.add(id)){return;}
  try {
   JSONObject obj=new JSONObject(headersJson); Map<String,String> headers=new HashMap<>();
   Iterator<String> keys=obj.keys();
   while(keys.hasNext()) {
    String name=keys.next(),value=obj.getString(name);
    if(value.contains("{{KEY}}")) {
     if(!KeyPolicy.maySend(vault.host(),AiHttp.hostOf(url)))throw new SecurityException();
     String key=vault.get();if(key==null)throw new SecurityException();
     value=value.replace("{{KEY}}",key);
    }
    headers.put(name,value);
   }
   http.postStream(id,url,headers,body,timeout,
    (rid,text)->{if(pending.contains(rid))emitSignal("http_chunk",rid,text);},
    (rid,status,text,error)->{pending.remove(rid);emitSignal("http_done",rid,status,status>=200&&status<300?text:"",status<0?"请求未完成":status>=300?"HTTP "+status:"");});
  } catch(Exception ex) {pending.remove(id);emitSignal("http_done",id,-4,"","Key 或请求头配置无效");}
 }
 /** System share sheet (text/plain). No permissions required. */
 @UsedByGodot public String shareText(String title, String text) {
  try {
   Activity a = godot.getActivity();
   if (a == null) return "error:no-activity";
   Intent i = new Intent(Intent.ACTION_SEND);
   i.setType("text/plain");
   i.putExtra(Intent.EXTRA_SUBJECT, title);
   i.putExtra(Intent.EXTRA_TEXT, text);
   a.startActivity(Intent.createChooser(i, title));
   return "ok";
  } catch (Exception e) { return "error:" + e.getClass().getSimpleName(); }
 }
 /** Save into public Downloads via MediaStore (API29+, no storage permission). */
 @UsedByGodot public String saveDownloads(String filename, String text) {
  return MediaStoreWriter.save(godot.getContext(), filename, text);
 }
 @Override public void onMainDestroy(){for(Integer id:pending)http.cancel(id);http.shutdown();pending.clear();}
}
