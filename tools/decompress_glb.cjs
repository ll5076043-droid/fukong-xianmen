// 把 meshopt + 量化的 GLB 还原成 Godot 能导入的普通 GLB（只读源文件，输出到新目录）
const { NodeIO } = require("@gltf-transform/core");
const { ALL_EXTENSIONS } = require("@gltf-transform/extensions");
const { dequantize } = require("@gltf-transform/functions");
const { MeshoptDecoder } = require("meshoptimizer");
const fs = require("fs"), path = require("path");
(async () => {
  await MeshoptDecoder.ready;
  const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ "meshopt.decoder": MeshoptDecoder });
  const [src, dst] = process.argv.slice(2); fs.mkdirSync(dst, { recursive: true });
  let n = 0;
  for (const f of fs.readdirSync(src).filter(f => f.endsWith(".glb"))) {
    const doc = await io.read(path.join(src, f));
    await doc.transform(dequantize());
    for (const e of doc.getRoot().listExtensionsUsed())
      if (["EXT_meshopt_compression", "KHR_mesh_quantization"].includes(e.extensionName)) e.dispose();
    await io.write(path.join(dst, f), doc); n++;
  }
  console.log("converted", n);
})().catch(e => { console.error(e); process.exit(1); });
