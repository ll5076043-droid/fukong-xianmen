import { createRequire } from 'node:module'
import { root, render } from './render.js'

const cli = process.env.DSH_INSTALL_DIR || '/home/harness/.local/lib/node_modules/@deepseek-ai/dsh'
const { defineTool } = createRequire(cli + '/package.json')('@deepseek-ai/dsh-tools')
export const inject = ['commands','tools','workingDirectory','sandboxPolicy']

export function apply(ctx) {
  const allowed = agent => !!agent && ctx.workingDirectory.get(agent.session) === root &&
    ctx.sandboxPolicy.resolve({session:agent.session}).mode === 'danger-full-access'
  let current, last = {text:'尚未采样。输入 /xmrender 开始双场景截图与性能分析。'}
  const shutdown = new AbortController()
  ctx.effect(() => async () => {
    shutdown.abort()
    await current?.done
  },'xianmen-render: stop active render')

  // An admitted capture belongs to the plugin, not to the short-lived command request.
  function run(action,{agent,signal}) {
    if (!allowed(agent)) throw new Error('请在浮空仙门项目根目录、完全访问模式下使用。')
    signal.throwIfAborted()
    if (!['start','status'].includes(action)) throw new Error('用法：/xmrender 或 /xmrender status')
    if (current) return `${current.phase}，已用 ${Math.floor((Date.now()-current.start)/1000)} 秒。输入 /xmrender status 查看进度和结果。`
    if (action === 'status') {
      if (last.error) throw new Error(last.error)
      return last.text
    }
    const job = current = {start:Date.now(), phase:'正在启动 Godot'}
    const stop = AbortSignal.any([shutdown.signal,AbortSignal.timeout(360000)])
    job.done = render(stop, phase => { job.phase = phase }).then(text => {last = {text}},error => {
      const reason = error.name === 'TimeoutError' ? '超过 6 分钟，请检查软件渲染负载。' : String(error.message).slice(0,1200)
      last = {error:`采样失败：${reason}\n输入 /xmrender 重试。`}
    }).finally(() => {current = undefined})
    return '已开始宗门和九州截图与性能采样，使用独立测试存档。约需 1–4 分钟，输入 /xmrender status 查看结果。'
  }
  ctx.commands.register({
    name:'xmrender', description:'浮空仙门 · 双场景截图与性能采样，输入 status 查看结果', input:{hint:'[status]'},
    handler(inv) {
      try { return {kind:'success',text:run(inv.rawInput.trim() || 'start', inv)} }
      catch (error) { return {kind:'error',text:error.message} }
    }
  })
  ctx.tools.register(defineTool({
    name:'xianmen_render',
    description:'Start a background Godot capture of sect and map using temporary saves, or check progress and get PNG and frame report paths. Software rendering, not device FPS. One run at a time.',
    parameters:{action:{type:'string',enum:['start','status'],required:true}},
    output:{schema:{type:'string'},render:(_,text)=>[{type:'text',text}]},
    async execute({action},exec) { return run(action,exec) }
  }), {when:({agent})=>allowed(agent)})
}
