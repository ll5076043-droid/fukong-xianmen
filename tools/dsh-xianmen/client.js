window.__ModuleLoader__.load({
  id: '@local/xianmen-console',
  factory(require) {
    const React = require('react')
    const h = React.createElement
    const ns = 'xianmenConsole'
    const zh = {
      title: '浮空仙门 · 开发控制台', status: '项目状态', scenes: '双场景检查', lod: '移动端 LOD 检查', pray: '祈天与重置测试', notes: '项目笔记', remember: '保存笔记',
      hint: '/xianmen · Godot 无界面检查使用临时存档，不测真机帧率。', noteHint: '本项目跨会话保存 · 500 字以内 · 请勿填写密钥', busy: '正在处理', failed: '操作失败', done: '已完成',
      placeholder: '记录决策、问题或下一步（最多 500 字，不要填写密钥）', previous: '较新', next: '较早', empty: '还没有项目笔记', saved: '已保存，本项目的其他会话可读取',
      access: '仅在本项目根目录且具有完全访问权限时可用', error: '命令不可用，请刷新后重试', log: '最近结果'
    }
    const en = {
      title: 'Xianmen development console', status: 'Project status', scenes: 'Check both scenes', lod: 'Check mobile LOD', pray: 'Test prayer and reset', notes: 'Project notes', remember: 'Save note',
      hint: '/xianmen · Headless checks use temporary saves. They do not measure device FPS.', noteHint: 'Shared across project sessions · 500 characters max · No secrets', busy: 'Working', failed: 'Failed', done: 'Done',
      placeholder: 'Decision, issue or next step (500 characters max, no secrets)', previous: 'Newer', next: 'Older', empty: 'No project notes yet', saved: 'Saved for other sessions in this project',
      access: 'Requires full access at the project root', error: 'Command unavailable. Refresh and retry.', log: 'Latest result'
    }
    const css = `
      .xm-console{box-sizing:border-box;width:94%;max-width:720px;margin:0 auto 6px;border:1px solid var(--dsw-alias-border-l2);border-radius:12px;background:var(--dsw-alias-button-elevated-fill);color:var(--dsw-alias-label-primary);font-size:13px;line-height:1.5}
      .xm-console summary{padding:7px 12px;cursor:pointer;font-weight:550}
      .xm-console .xm-body{padding:0 12px 10px;max-height:36vh;overflow:auto;overscroll-behavior:contain}
      .xm-console .xm-row{display:flex;gap:6px;flex-wrap:wrap;align-items:center}
      .xm-console button,.xm-console input{box-sizing:border-box;min-height:32px;border:1px solid var(--dsw-alias-border-l3);border-radius:8px;background:inherit;color:inherit;font:inherit;padding:4px 9px}
      .xm-console button{cursor:pointer}.xm-console button:hover:not(:disabled){background:var(--dsw-alias-button-floating-hover)}
      .xm-console button:disabled{opacity:.55;cursor:default}.xm-console input{flex:1 1 220px;min-width:0;max-width:100%}
      .xm-console .xm-hint{color:var(--dsw-alias-label-secondary);margin:6px 0;font-size:12px}
      .xm-console .xm-result{margin:6px 0;white-space:pre-wrap;overflow-wrap:anywhere;font-size:12px;background:var(--dsw-alias-card-fill);border-radius:8px;padding:8px;max-height:16vh;overflow:auto}
      .xm-console :focus-visible{outline:2px solid var(--dsw-alias-border-selected);outline-offset:1px}`
    function Panel({sessionId, t, send}) {
      const [draft, setDraft] = React.useState('')
      const [busy, setBusy] = React.useState('')
      const [result, setResult] = React.useState(null)
      const lock = React.useRef(false)
      async function run(action, page = 1) {
        if (lock.current) return
        lock.current = true
        setBusy(action)
        try {
          const arg = action === 'remember' ? ' ' + draft.trim() : action === 'notes' ? ' ' + page : ''
          const reply = await send(sessionId, '/xianmen ' + action + arg, [])
          if (!reply.ok) throw new Error(reply.error.message)
          const r = reply.value?.result
          if (!r) throw new Error(t('error'))
          if (r.kind === 'error') throw new Error(r.text === 'ACCESS' ? t('access') : r.text)
          if (action === 'remember') setDraft('')
          setResult({action, page, text:r.text || ''})
        } catch (e) { setResult({action, failed:true, text:e.message || t('error')}) }
        finally { lock.current = false; setBusy('') }
      }
      const button = (key, action = key, page = 1, disabled = false) => h('button', {
        key, type:'button', disabled:!!busy || disabled, onClick:() => run(action, page)
      }, t(key))
      const notes = result?.action === 'notes' && !result.failed
      return h('details', {className:'xm-console'},
        h('summary', null, t('title'), busy ? ' · ' + t('busy') : result && h('span', {
          style:{color:result.failed ? 'var(--dsw-alias-state-error-primary)' : 'var(--dsw-alias-state-success-primary)'}
        }, ' · ' + t(result.action) + ' · ' + t(result.failed ? 'failed' : 'done'))), h('style', null, css),
        h('div', {className:'xm-body'},
          h('div', {className:'xm-row'}, ['status','scenes','lod','pray','notes'].map(k => button(k))),
          h('div', {className:'xm-hint'}, t('hint'), h('br'), t('noteHint')),
          h('div', {className:'xm-row'},
            h('input', {value:draft, disabled:!!busy, maxLength:500, placeholder:t('placeholder'), 'aria-label':t('placeholder'),
              onChange:e => setDraft(e.target.value), onKeyDown:e => {
                e.stopPropagation()
                if (e.key === 'Enter' && !e.nativeEvent.isComposing) { e.preventDefault(); if (draft.trim()) run('remember') }
              }}), button('remember','remember',1,!draft.trim())),
          h('div', {role:'status', 'aria-live':'polite'}, busy ? t(busy) + ' · ' + t('busy') + '…' : result &&
            h(React.Fragment,null,
              h('div',{className:'xm-hint'},t(result.action) + ' · ' + t(result.failed ? 'failed' : 'done')),
              h('div',{className:'xm-result',tabIndex:0,'aria-label':t('log')}, result.failed ? result.text : result.action === 'remember' ? t('saved') : result.text || t('empty')),
              notes && h('div',{className:'xm-row'},button('previous','notes',result.page - 1,result.page === 1),button('next','notes',result.page + 1,!result.text.endsWith('\n…')))
            ))))
    }
    return {
      inject:['slots','locale','remote','remote.commands'],
      apply(ctx) {
        ctx.effect(() => ctx.locale.register(ns, {zh,en}), 'xianmen: locales')
        function Dock({sessionId, useProjection, t}) {
          const dir = useProjection('workingDirectory')
          if (!sessionId || dir !== '/home/ubuntu/projects/fukong-xianmen') return null
          return h(Panel,{key:sessionId, sessionId, t, send:(...args) => ctx.remote.commands.execute(...args)})
        }
        ctx.slots.inject('conversation.input.dock', () => ctx.slots.register({
          name:'conversation.input.dock', id:'local-xianmen-console', order:25, locale:ns
        },Dock))
      }
    }
  }
})
