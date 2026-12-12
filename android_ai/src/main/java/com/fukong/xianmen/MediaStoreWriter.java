package com.fukong.xianmen;

import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.net.Uri;
import android.os.Build;
import android.provider.MediaStore;

import java.io.OutputStream;
import java.nio.charset.StandardCharsets;

/**
 * Save a text file into the public Downloads collection via MediaStore.
 * API 29+ requires NO storage permission for MediaStore.Downloads writes.
 * Isolated in its own class so pre-29 devices never trigger class loading of it.
 */
final class MediaStoreWriter {
 private MediaStoreWriter() {}

 static String save(Context ctx, String filename, String text) {
  try {
   if (Build.VERSION.SDK_INT < 29) return "error:needs-api-29";
   ContentValues v = new ContentValues();
   v.put(MediaStore.Downloads.DISPLAY_NAME, filename);
   v.put(MediaStore.Downloads.MIME_TYPE, "application/json");
   v.put(MediaStore.Downloads.RELATIVE_PATH, android.os.Environment.DIRECTORY_DOWNLOADS);
   v.put(MediaStore.Downloads.IS_PENDING, 1);
   ContentResolver cr = ctx.getContentResolver();
   Uri uri = cr.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
   if (uri == null) return "error:insert-failed";
   try (OutputStream os = cr.openOutputStream(uri)) {
    if (os == null) return "error:no-stream";
    os.write(text.getBytes(StandardCharsets.UTF_8));
   }
   ContentValues done = new ContentValues();
   done.put(MediaStore.Downloads.IS_PENDING, 0);
   cr.update(uri, done, null, null);
   return "ok";
  } catch (Throwable t) {
   return "error:" + t.getClass().getSimpleName();
  }
 }
}
