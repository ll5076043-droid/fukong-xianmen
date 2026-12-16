import { spawn } from 'node:child_process'
import { lstat, readFile, readdir, realpath } from 'node:fs/promises'
import { createRequire } from 'node:module'
import { createInterface } from 'node:readline'
import { fileURLToPath } from 'node:url'

const root = '/home/ubuntu/projects/fukong-xianmen'
const driver = fileURLToPath(new URL('./build.py', import.meta.url))
const cli = process.env.DSH_INSTALL_DIR || '/home/harness/.local/lib/node_modules/@deepseek-ai/dsh'
const { defineTool } = createRequire(cli + '/package.json')('@deepseek-ai/dsh-tools')
export const inject = ['commands', 'tools', 'workingDirectory', 'sandboxPolicy']

async function history() {
  const base = `${root}/build`
  const empty = '没有找到已完成的测试包。输入 /xmapk 开始构建。'
  if (await realpath(base).catch(() => '') !== base) return empty
  let latest
  for (const entry of await readdir(base, { withFileTypes: true })) {
    if (!entry.isDirectory() || !/^xm-apk-[a-z0-9_]{8}$/.test(entry.name)) continue
    const dir = `build/${entry.name}`
    const path = `${root}/${dir}/report.txt`
    try {
      const stat = await lstat(path)
      if (!stat.isFile() || stat.size > 8192 || latest?.date >= stat.mtime) continue
      const text = (await readFile(path, 'utf8')).trim()
      const file = text.match(/^(?:APK：)?(build\/xm-apk-[a-z0-9_]+)\/(fukong-xianmen-v\d+-debug\.apk)$/m)
      if (!file || file[1] !== dir || !/^SHA-256: [a-f0-9]{64}$/m.test(text)) continue
      if (!(await lstat(`${root}/${dir}/${file[2]}`)).isFile()) continue
      latest = { date: stat.mtime, text, dir }
    } catch (error) {
      if (error.code !== 'ENOENT') throw error
    }
  }
  if (!latest) return empty
  return `最近成功产物（历史记录，${latest.date.toISOString()}，非本次构建）\n${latest.text}\n报告：${latest.dir}/report.txt`
}

function start(job) {
  const child = spawn('/usr/bin/python3', ['-I', '-u', driver], {
    cwd: root, detached: true, stdio: ['ignore', 'pipe', 'pipe'],
    env: { PATH: '/usr/bin:/bin', LANG: 'C.UTF-8' }
  })
  let failure = '', reason = '', report, killTimer
  const lines = createInterface({ input: child.stdout })
  lines.on('line', line => {
    if (report) report.push(line)
    else if (line === 'OK') report = []
    else if (line.startsWith('输出目录：')) job.dir = line.slice(5)
    else job.phase = line
  })
  child.stderr.setEncoding('utf8').on('data', data => { failure = (failure + data).slice(-1500) })
  child.on('error', err => { failure = err.message })
  const signal = sig => {
    if (!child.pid) return
    try { process.kill(-child.pid, sig) } catch (e) { if (e.code !== 'ESRCH') failure = e.message }
  }
  job.stop = message => {
    if (reason) return
    reason = message
    signal('SIGTERM')
    killTimer = setTimeout(() => signal('SIGKILL'), 5000)
  }
  const timer = setTimeout(() => job.stop('已超过 20 分钟，请检查 Gradle 网络与磁盘空间。'), 1200000)
  return new Promise(resolve => child.once('close', (code, sig) => {
    clearTimeout(timer)
    clearTimeout(killTimer)
    lines.close()
    if (!reason && code === 0 && report?.length) {
      const heading = report.some(s => s.startsWith('场景退出异常')) ? '构建成功，场景退出有异常' : '构建成功'
      resolve({ text: [heading, ...report, `报告：${job.dir}/report.txt`].join('\n') })
    } else {
      const dir = job.dir ? `\n输出目录：${job.dir}（如已生成，请查阅 build.log）` : ''
      resolve({ error: `构建失败 · ${job.phase}：${reason || failure.trim() || sig || `退出码 ${code}`}${dir}\n输入 /xmapk 重试。` })
    }
  }))
}

export function apply(ctx) {
  const allowed = agent => !!agent && ctx.workingDirectory.get(agent.session) === root &&
    ctx.sandboxPolicy.resolve({ session: agent.session }).mode === 'danger-full-access'
  let active, last
  ctx.effect(() => async () => {
    active?.stop('插件已停止')
    await active?.done
  }, 'xianmen-apk: stop build')

  function run(action, { agent, signal }) {
    if (!allowed(agent)) throw new Error('请在浮空仙门项目根目录以完全访问模式使用。')
    signal.throwIfAborted()
    if (!['start', 'status'].includes(action)) throw new Error('用法：/xmapk 或 /xmapk status')
    if (active) {
      const seconds = Math.floor((Date.now() - active.started) / 1000)
      const dir = active.dir ? `\n输出目录：${active.dir}` : ''
      return `${action === 'start' ? '已有构建，未重复启动。' : ''}${active.phase}，已用 ${seconds} 秒。输入 /xmapk status 查看结果。${dir}`
    }
    if (action === 'status') {
      if (last?.error) throw new Error(last.error)
      return last?.text ?? history()
    }
    const job = { started: Date.now(), phase: '准备构建' }
    job.done = start(job).then(result => { last = result }).finally(() => { active = undefined })
    active = job
    return '已开始后台构建 ARM64 调试包，通常需几分钟。独立包名，不使用正式签名，不连接设备。输入 /xmapk status 查看进度和结果。'
  }
  ctx.commands.register({
    name: 'xmapk', description: '浮空仙门 · 项目根目录、完全访问 · 仅构建 Android 调试包，输入 status 查看结果', input: { hint: '[status]' },
    async handler(inv) {
      try { return { kind: 'success', text: await run(inv.rawInput.trim() || 'start', inv) } }
      catch (error) { return { kind: 'error', text: error.message } }
    }
  })
  ctx.tools.register(defineTool({
    name: 'xianmen_apk',
    description: 'Build an isolated ARM64 debug APK of 浮空仙门 in the background, or get its status, checks and output paths. Gradle may download dependencies. No release signing or device installation.',
    parameters: { action: { type: 'string', enum: ['start', 'status'], required: true } },
    output: { schema: { type: 'string' }, render: (_, text) => [{ type: 'text', text }] },
    async execute({ action }, exec) { return run(action, exec) }
  }), { when: ({ agent }) => allowed(agent) })
}
