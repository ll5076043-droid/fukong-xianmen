from pathlib import Path
import zipfile,io,os
root=Path(__file__).resolve().parents[1]
source=Path(os.environ.get("GODOT_ANDROID_SOURCE",str(Path.home()/".local/share/godot/export_templates/4.7.2.stable/android_source.zip")))
if not source.exists():
    local = root / "build/xm-apk-tools/templates/android_source.zip"
    if local.exists():
        source = local
with zipfile.ZipFile(source) as z:
 with zipfile.ZipFile(io.BytesIO(z.read("libs/release/godot-lib.template_release.aar"))) as aar:
  dest=root/"android_ai/libs";dest.mkdir(parents=True,exist_ok=True)
  (dest/"godot-api.jar").write_bytes(aar.read("classes.jar"))
sdk=os.environ.get("ANDROID_HOME",str(Path.home()/"android-sdk"))
(root/"android_ai/local.properties").write_text("sdk.dir="+sdk+"\n")
print("ANDROID_API_PREPARED",source)
