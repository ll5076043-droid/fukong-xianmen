import { spawn } from 'node:child_process'
import { closeSync, mkdirSync, mkdtempSync, openSync, realpathSync, writeFileSync } from 'node:fs'
import { lstat, readFile, readdir } from 'node:fs/promises'
import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'

const root = '/home/ubuntu/projects/fukong-xianmen'
const base = `${root}/build`
const cli = process.env.DSH_INSTALL_DIR || '/home/harness/.local/lib/node_modules/@deepseek-ai/dsh'
const { defineTool } = createRequire(cli + '/package.json')('@deepseek-ai/dsh-tools')
export const inject = ['commands', 'tools', 'workingDirectory', 'sandboxPolicy']

const stages = {
  sound: ['配乐与音效', 'sound.py'],
  optimize: ['贴图与模型分析', 'optimize.py'],
  model: ['听澜仙亭', 'model.py'],
  disciple: ['云岫弟子', 'model.py'],
  art: ['AI 绘图', 'art.py'],
  test: ['离线回归', 'regress.py']
}
const actions = ['help', 'all', ...Object.keys(stages), 'status', 'stop']
const help = `浮空仙门 · 创作与测试工坊（项目根目录 / 完全访问）
/xmstudio all  依次运行下列六项，约 10–20 分钟。单项失败仍会继续。
/xmstudio sound 2026  循环配乐及 8 个音效，种子可省略
/xmstudio optimize 1024  候选贴图长边 512 / 1024 / 2048 和模型统计
/xmstudio model  仙亭 · /xmstudio disciple  弟子（Blender、GLB、低模、动画、预览）
/xmstudio art landscape 81145  本机 CPU 出图，通常需数分钟
  可换 portrait / icon / tile；种子 0–999999，后面可加英文主题，例如 /xmstudio art icon 82 jade lotus
/xmstudio test  临时副本运行 Godot 导入和离线测试，非真机
/xmstudio status  进度、分项结果及目录 · /xmstudio stop  停止本会话启动的任务
不改原件。输出保存在 build/xm-studio-*/，停用插件会中止任务。`

function parameters(action, option) {
  if (!actions.includes(action)) throw new Error('未知操作。输入 /xmstudio 查看示例。')
  const args = option ? option.split(/\s+/) : []
  const seed = x => /^\d{1,6}$/.test(x)
  if (action === 'art') {
    const [style = 'landscape', n = '81145', ...rest] = args
    const subject = rest.join(' ')
    if (!['landscape', 'portrait', 'icon', 'tile'].includes(style) || !seed(n) ||
        (subject && !/^[a-zA-Z0-9][a-zA-Z0-9 ,.'-]{0,199}$/.test(subject))) {
      throw new Error('用法：/xmstudio art [landscape|portrait|icon|tile] [0–999999] [英文主题，限 200 字符]')
    }
    return [style, n, subject]
  }
  if (action === 'sound' && option && !seed(option)) throw new Error('用法：/xmstudio sound [0–999999]')
  if (action === 'optimize' && option && !['512','1024','2048'].includes(option)) throw new Error('用法：/xmstudio optimize [512|1024|2048]')
  if (args.length && !['sound','optimize'].includes(action)) throw new Error(`用法：/xmstudio ${action}（不带参数）`)
  return action === 'disciple' ? ['disciple'] : args
}

function step(job, name, args) {
  const path = `${job.dir}/${name}`
  mkdirSync(path, { mode: 0o700 })
  const script = fileURLToPath(new URL(stages[name][1], import.meta.url))
  const log = openSync(`${path}.log`, 'wx', 0o600)
  let child
  try {
    child = spawn('/usr/bin/python3', ['-I', '-u', script, path, ...args], {
      cwd: root, detached: true, stdio: ['ignore', log, log],
      env: { PATH: '/usr/bin:/bin', LANG: 'C.UTF-8', HOME: job.dir, OPENBLAS_NUM_THREADS: '1', OMP_NUM_THREADS: '2' }
    })
  } finally { closeSync(log) }
  return new Promise(resolve => {
    let reason
    job.terminate = message => {
      if (reason) return
      reason = message
      // The Python driver and its worker processes form a private process group.
      if (child.pid) {
        try { process.kill(-child.pid, 'SIGKILL') } catch (e) { if (e.code !== 'ESRCH') reason += `：${e.message}` }
      }
    }
    const timer = setTimeout(() => job.terminate('运行超时'), (name === 'art' ? 1200 : 900) * 1000)
    child.once('error', e => { reason = e.message })
    child.once('close', async (code, signal) => {
      clearTimeout(timer)
      job.terminate = undefined
      let line
      try {
        const text = await readFile(`${path}.log`, 'utf8')
        line = text.trim().split(/[\r\n]+/).at(-1)?.slice(-450)
      } catch (e) { reason ||= e.message }
      const ok = !reason && code === 0 && !!line
      const label = ok ? '完成' : job.cancelled ? '已取消' : '未通过'
      resolve({ ok, text: `${label} · ${name}/  ${reason || line || signal || `退出码 ${code}`}${ok ? '' : `（见 ${name}.log）`}` })
    })
  })
}

function describe(job, done = false) {
  const seconds = Math.floor((Date.now() - job.start) / 1000)
  const ok = job.results.filter(r => r.ok).length
  const title = job.cancelled ? '工坊已停止' : !done ? `正在运行 ${job.results.length + 1}/${job.queue.length} · ${stages[job.current][0]}` : ok === job.queue.length ? '工坊全部完成' : '工坊有未通过项'
  const lines = [`${title} · ${ok}/${job.queue.length} 项成功 · ${seconds} 秒`, `目录：${job.relative}/`]
  for (const [i, name] of job.queue.entries()) {
    const item = job.results[i]
    if (!item && !done) break
    lines.push(item?.text ?? `未运行 · ${name}/`)
    if (!item?.ok) lines.push(`重试：/xmstudio ${name}${job.option ? ' ' + job.option : ''}`)
  }
  if (!done) lines.push('用 /xmstudio status 查看进度，/xmstudio stop 停止。')
  else {
    if (ok < job.queue.length) lines.push('已完成的产物仍可用；未完成的目录可能只有部分文件。')
    lines.push(`汇总：${job.relative}/summary.txt`)
  }
  return { error: done && ok < job.queue.length, text: lines.join('\n') }
}

async function run(job) {
  for (const name of job.queue) {
    if (job.cancelled) break
    job.current = name
    try {
      job.results.push(await step(job, name, parameters(name, job.option)))
    } catch (e) {
      job.results.push({ ok: false, text: `未通过 · ${name}/  ${e.message}` })
    }
  }
  const result = describe(job, true)
  writeFileSync(`${job.dir}/summary.txt`, result.text + '\n', { flag: 'wx', mode: 0o600 })
  return result
}

async function history() {
  let latest
  for (const entry of await readdir(base, { withFileTypes: true })) {
    if (!entry.isDirectory() || !/^xm-studio-[A-Za-z0-9]{6}$/.test(entry.name)) continue
    const file = `${base}/${entry.name}/summary.txt`
    const stat = await lstat(file).catch(() => null)
    if (stat?.isFile() && stat.size < 16384 && (!latest || stat.mtimeMs > latest.time)) latest = { file, time: stat.mtimeMs }
  }
  if (!latest) return { text: '暂无工坊记录。输入 /xmstudio 查看示例。' }
  const text = await readFile(latest.file, 'utf8')
  return { error: !text.startsWith('工坊全部完成'), text: `历史结果（${new Date(latest.time).toISOString()}，未重新运行）\n${text.trim()}` }
}

export function apply(ctx) {
  const allowed = agent => !!agent && ctx.workingDirectory.get(agent.session) === root &&
    ctx.sandboxPolicy.resolve({ session: agent.session }).mode === 'danger-full-access'
  let active, last
  const cancel = job => { job.cancelled = true; job.terminate?.('任务已停止') }
  ctx.effect(() => async () => {
    if (active) { cancel(active); await active.done }
  }, 'xianmen-studio: stop workers')

  async function dispatch(action, option, { agent, signal }) {
    if (!allowed(agent)) throw new Error('请在浮空仙门项目根目录以完全访问模式使用。')
    signal.throwIfAborted()
    parameters(action, option)
    if (action === 'help') return { text: help }
    if (action === 'stop') {
      if (!active) return { text: '没有运行中的工坊任务。' }
      if (agent.session !== active.owner) throw new Error('只能在发起任务的会话中停止。')
      const job = active
      cancel(job)
      await job.done
      return { text: last.text }
    }
    if (active) {
      const status = describe(active)
      return action === 'status' ? status : { error: true, text: `已有任务，未重复启动。\n${status.text}` }
    }
    if (action === 'status' && last) return last
    try { mkdirSync(base, { mode: 0o700 }) } catch (e) {
      if (e.code !== 'EEXIST') throw e
    }
    if (realpathSync(base) !== base) throw new Error('项目 build 目录路径异常')
    if (action === 'status') return history()
    const dir = mkdtempSync(`${base}/xm-studio-`)
    const job = { dir, relative: dir.slice(root.length + 1), queue: action === 'all' ? Object.keys(stages) : [action],
      owner: agent.session, option, results: [], start: Date.now() }
    active = job
    job.done = run(job).then(result => { last = result }, e => {
      last = { error: true, text: `工坊异常：${e.message}。输出目录：${job.relative}/` }
    }).finally(() => { active = undefined })
    return { text: `已在后台启动${action === 'all' ? '全部任务，预计 10–20 分钟' : stages[action][0]}。\n${describe(job).text}` }
  }
  ctx.commands.register({
    name: 'xmstudio', description: '浮空仙门 · 本地 AI 绘图、Blender、贴图、音效和回归。直接输入看示例，all 运行全部',
    input: { hint: '[all|art|model|disciple|optimize|sound|test|status|stop]' },
    async handler(inv) {
      const [action, ...args] = inv.rawInput.trim().split(/\s+/)
      try {
        const result = await dispatch(action || 'help', args.join(' '), inv)
        return { kind: result.error ? 'error' : 'success', text: result.text }
      } catch (e) { return { kind: 'error', text: e.message } }
    }
  })
  ctx.tools.register(defineTool({
    name: 'xianmen_studio',
    description: 'Run local 浮空仙门 asset creation or isolated Godot regression in the background. Output copies only. Status returns progress, results and paths; stop cancels only this session’s run.',
    parameters: {
      action: { type: 'string', enum: actions, required: true },
      option: { type: 'string', description: 'art: landscape|portrait|icon|tile [seed 0–999999] [short English subject]; sound: seed; optimize: 512|1024|2048. Omit otherwise.' }
    },
    output: { schema: { type: 'string' }, render: (_, text) => [{ type: 'text', text }] },
    async execute({ action, option }, exec) {
      const result = await dispatch(action, option?.trim() || '', exec)
      if (result.error) throw new Error(result.text)
      return result.text
    }
  }), { when: ({ agent }) => allowed(agent) })
}
