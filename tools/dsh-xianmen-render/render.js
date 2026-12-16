import { spawn, execFile } from 'node:child_process'
import { createHash } from 'node:crypto'
import { mkdtemp, readFile, realpath, rm, writeFile } from 'node:fs/promises'
import { join, relative } from 'node:path'
import { promisify } from 'node:util'
import { fileURLToPath } from 'node:url'

export const root = '/home/ubuntu/projects/fukong-xianmen'
const bin = join(root, 'build/xm-display/usr/bin')
const capture = fileURLToPath(new URL('capture.gd', import.meta.url))
const scenes = {sect:'宗门', map:'九州'}
const runFile = promisify(execFile)

async function display() {
  for (const [name, hash] of Object.entries({
    Xvfb:'0081b27338b510ec5e2068a93c6db31480872de9bb082f347f3747ef1648e794',
    'xvfb-run':'48ee444c30fdaaede4cc311644b30e554162e956f949b206858e37eb8ba1ae05'
  })) {
    const data = await readFile(join(bin,name)).catch(() => null)
    if (!data || createHash('sha256').update(data).digest('hex') !== hash)
      throw new Error('虚拟显示依赖缺失或版本不符，请按 tools/dsh-xianmen-render/SETUP.md 恢复 Xvfb')
  }
}

function draw(temp, signal, progress) {
  const env = {PATH:`${bin}:/usr/bin:/bin`, LANG:'C.UTF-8', HOME:process.env.HOME,
    TMPDIR:temp, XDG_RUNTIME_DIR:temp, XDG_DATA_HOME:temp, XDG_CONFIG_HOME:temp, XDG_CACHE_HOME:temp,
    XM_TEMP:temp, LIBGL_ALWAYS_SOFTWARE:'1', FUKONG_DAYFRAC:'0.45'}
  const args = ['-a','-s','-screen 0 800x1400x24 -nolisten tcp','/usr/local/bin/godot','--path',root,
    '--display-driver','x11','--rendering-method','gl_compatibility','--audio-driver','Dummy',
    '--disable-vsync','--resolution','720x1280','--quit-after','80','--script',capture]
  signal.throwIfAborted()
  return new Promise((resolve,reject) => {
    const child = spawn(join(bin,'xvfb-run'),args,{cwd:root,env,detached:true,stdio:['ignore','pipe','pipe']})
    let log = '', failure
    const cancel = () => {
      failure ??= signal.reason ?? new Error('Render cancelled')
      if (child.pid) {
        try { process.kill(-child.pid, 'SIGTERM') } catch (e) { if (e.code !== 'ESRCH') failure = e }
      }
    }
    signal.addEventListener('abort',cancel,{once:true})
    for (const stream of [child.stdout,child.stderr]) {
      stream.setEncoding('utf8')
      stream.on('data', text => {
        if (failure) return
        const tail = log.slice(-32) + text
        log += text
        for (const match of tail.matchAll(/XM_WARMUP (sect|map) /g)) progress(`正在采样${scenes[match[1]]}`)
        if (log.length > 2_000_000) { failure = new Error('Godot log exceeds 2 MB'); cancel() }
      })
    }
    child.on('error',e => {failure = e})
    child.on('close',code => {
      signal.removeEventListener('abort',cancel)
      if (failure) return reject(failure)
      const lines = log.split('\n')
      const leaks = lines.filter(s => /^ERROR: Texture with GL ID of \d+: leaked \d+ bytes\.$/.test(s))
      const issues = lines.filter((s,i) => (/ERROR:/.test(s) && !leaks.includes(s)) ||
        (/^\s+at:/.test(s) && /ERROR:/.test(lines[i-1]) && !leaks.includes(lines[i-1])))
      if (code !== 0 || !lines.includes('XM_RENDER_COMPLETE') || issues.length)
        return reject(new Error(`Godot exit ${code}: ${issues.length ? issues.join('\n').slice(0,1200) : log.slice(-1200)}`))
      resolve({leaks, warnings:[...new Set(lines.filter(s => s.startsWith('WARNING:')))]})
    })
  })
}

export function summarize(frames) {
  const mean = key => frames.reduce((sum,f) => sum + f[key],0) / frames.length
  const wall = frames.map(f => f.ms).sort((a,b) => a-b)
  if (!frames.length || frames.some(f => !['ms','draw','primitives','shadow_draw'].every(k => Number.isFinite(f[k]) && f[k] >= 0) || !f.ms) || !mean('draw') || !mean('primitives'))
    throw new Error('无效渲染采样 / Invalid render samples')
  return {avg_ms:mean('ms'),max_ms:wall.at(-1),avg_draw:mean('draw'),avg_shadow_draw:mean('shadow_draw'),avg_primitives:mean('primitives')}
}

export async function render(signal, progress = () => {}) {
  await display()
  const shots = join(root,'shots')
  if (await realpath(shots) !== shots) throw new Error('Unexpected shots directory')
  const git = async (...args) => (await runFile('/usr/bin/git',args,{cwd:root,timeout:5000,signal,
    env:{HOME:process.env.HOME,PATH:'/usr/bin:/bin',GIT_OPTIONAL_LOCKS:'0'}})).stdout.trim()
  const revision = await git('rev-parse','--short','HEAD')
  const dirty = Boolean(await git('status','--porcelain'))
  const temp = await mkdtemp('/tmp/xm-render-')
  try {
    const {warnings,leaks} = await draw(temp,signal,progress)
    progress('正在保存截图与报告')
    const outcome = leaks.length ? `截图已生成，但有 ${leaks.length} 处纹理泄漏错误，详见报告。` : '截图与采样完成。'
    signal.throwIfAborted()
    const data = JSON.parse(await readFile(join(temp,'samples.json'),'utf8'))
    Object.assign(data,{revision,dirty,warnings,leaks,utc:new Date().toISOString()})
    const files = {}
    const rows = []
    for (const [key,name] of Object.entries(scenes)) {
      const scene = data.scenes[key]
      const png = await readFile(join(temp,key+'.png'))
      if (png.subarray(0,8).toString('hex') !== '89504e470d0a1a0a' || png.readUInt32BE(16) !== scene.width || png.readUInt32BE(20) !== scene.height || scene.frames.length !== data.samples)
        throw new Error('Incomplete render: '+key)
      const m = scene.summary = summarize(scene.frames)
      files[key+'.png'] = png
      rows.push(`| [${name}](${key}.png) | ${scene.width}×${scene.height} | ${m.avg_ms.toFixed(1)} | ${m.max_ms.toFixed(1)} | ${m.avg_draw.toFixed(1)} | ${m.avg_shadow_draw.toFixed(1)} | ${Math.round(m.avg_primitives)} |`)
    }
    const label = `${revision}${dirty?'（含未提交改动）':''} · Godot ${data.godot} · ${data.renderer} · ${data.adapter}`
    const method = `测试存档 s2_full，暂停模拟，晴天，均衡画质。每场景预热 ${data.warmup} 帧，采样 ${data.samples} 帧；截图在采样之后。软件渲染仅供同环境对照，不代表手机帧率。`
    const table = ['| 场景 | 分辨率 | 平均帧间隔 ms | 最慢帧 ms | 可见绘制/帧 | 阴影绘制/帧 | 可见图元/帧 |','|---|---|---:|---:|---:|---:|---:|',...rows].join('\n')
    files['report.md'] = `# 浮空仙门 · 双场景渲染\n\n${data.utc} · ${label}\n\n**${outcome}**\n\n${method}\n\n${table}\n\n${leaks.length ? leaks.join('\n\n')+'\n\n' : ''}帧间隔按相邻两次渲染完成的实际时间计算，包含等待。绘制次数和图元是主视口计数的均值，图元不等于模型三角面数。\n\n[逐帧数据](samples.json)\n\n## 引擎警告（已去重）\n\n${warnings.map(w => '- '+w).join('\n') || '无'}\n`
    files['samples.json'] = JSON.stringify(data,null,2)+'\n'
    signal.throwIfAborted()
    const dir = await mkdtemp(join(shots,`xm-${data.utc.slice(0,19).replaceAll(':','')}-`))
    for (const [name,content] of Object.entries(files)) await writeFile(join(dir,name),content,{flag:'wx'})
    const folder = relative(root,dir)
    const summary = Object.entries(scenes).map(([k,n]) => {
      const {summary:m,width,height} = data.scenes[k]
      return `${n} ${width}×${height} · ${folder}/${k}.png\n平均 ${m.avg_ms.toFixed(1)} ms，最慢 ${m.max_ms.toFixed(1)} ms，可见绘制 ${m.avg_draw.toFixed(1)} 次/帧，图元 ${Math.round(m.avg_primitives)}/帧`
    })
    return [outcome,folder+'/report.md',...summary,method,`${folder}/samples.json · ${warnings.length} 种警告见报告`].join('\n')
  } finally {
    if (!/^\/tmp\/xm-render-[a-zA-Z0-9]{6}$/.test(temp) || await realpath(temp) !== temp) throw new Error('Unexpected temporary directory')
    await rm(temp,{recursive:true,force:true})
  }
}
