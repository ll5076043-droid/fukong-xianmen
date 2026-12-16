import { execFile } from 'node:child_process'
import { mkdtemp, readFile, realpath, rm, writeFile } from 'node:fs/promises'
import { dirname, join } from 'node:path'
import { promisify } from 'node:util'

export const root = '/home/ubuntu/projects/fukong-xianmen'
const binary = '/usr/local/bin/godot'
const exec = promisify(execFile)
const options = { cwd: root, killSignal: 'SIGKILL', timeout: 5000, maxBuffer: 1024 * 1024,
  env: { HOME: process.env.HOME, PATH: '/usr/local/bin:/usr/bin:/bin', LANG: 'C.UTF-8', GIT_OPTIONAL_LOCKS: '0' } }

export async function status(signal) {
  const run = async (bin, ...args) => (await exec(bin, args, { ...options, signal })).stdout.trimEnd()
  const [presets, project, engine, head, files] = await Promise.all([
    readFile(join(root, 'export_presets.cfg'), 'utf8'), readFile(join(root, 'project.godot'), 'utf8'),
    run(binary, '--version').catch(e => `unavailable: ${e.code}`),
    run('/usr/bin/git', 'log', '-1', '--format=%h %s'),
    run('/usr/bin/git', 'status', '--porcelain', '--untracked-files=normal')
  ])
  const code = presets.match(/^version\/code=(\d+)/m)?.[1]
  const version = presets.match(/^version\/name="([^"]+)"/m)?.[1]
  const target = project.match(/^config\/features=PackedStringArray\("([^"]+)"/m)?.[1]
  return [`Android v${code ?? '?'} · ${version ?? '?'}`, `Godot ${engine} · project ${target ?? '?'}${engine.startsWith(target + '.') ? '' : ' ⚠'}`,
    `Git ${head.slice(0, 200)}`, `Δ ${files ? files.split('\n').length : 0}`, files.length > 1200 ? files.slice(0,1200) + '…' : files].join('\n').trim()
}

const tests = {
  lod: ['mobile_lod_test.gd', '/tmp/fk-mobile-lod/', 'MOBILE_LOD_ALL_PASS'],
  pray: ['v59_pray_test.gd', '/tmp/v59-pray/', 'V59_PRAY_ALL_PASS']
}

export async function check(action, signal) {
  const temp = await mkdtemp('/tmp/xianmen-dsh-')
  try {
    const args = ['--headless', '--path', root]
    let markers
    if (action === 'scenes') {
      args.push('--quit-after', '180', '--', '--stats')
      markers = ['SCENE sect built_ms=', 'SCENE map built_ms=', 'STATS_DONE']
    } else {
      if (!Object.hasOwn(tests, action)) throw new Error('Unknown check')
      const [file, old, pass] = tests[action]
      const src = await readFile(join(root, 'tests', file), 'utf8')
      if (!src.includes(`SaveData.dir = "${old}"`)) throw new Error(`Check save path in ${file}`)
      const script = join(temp, file)
      await writeFile(script, src.replaceAll(old, temp + '/saves/'), { flag: 'wx' })
      args.push('--quit-after', '300', '--script', script)
      markers = [pass]
    }
    const env = { ...options.env, XDG_DATA_HOME: temp, XDG_CONFIG_HOME: temp, XDG_CACHE_HOME: temp, TMPDIR: temp }
    const start = Date.now()
    let output
    try {
      const { stdout, stderr } = await exec(binary, args, { ...options, signal, env, timeout: 45000 })
      output = stdout + '\n' + stderr
    } catch (e) {
      signal.throwIfAborted()
      throw new Error(`${action}: ${e.killed ? 'timeout / output limit' : e.code}\n${String(e.stderr || e.stdout || e.message).slice(0, 1600)}`)
    }
    const issues = [...new Set(output.split('\n').filter((s,i,lines) => /ERROR:|^FAIL /.test(s) ||
      (/^\s+at: .*\(res:\/\//.test(s) && /ERROR:/.test(lines[i-1]))))]
    const missing = markers.filter(m => !output.includes(m))
    if (issues.length || missing.length) throw new Error([action, ...issues, ...missing.map(s => 'Missing: ' + s)].join('\n').slice(0, 1600))
    const lines = output.split('\n').filter(s => /^(Godot Engine|SCENE |STATS_DONE|corridor triangles:|bone samples:|\w+_ALL_PASS|WARNING:)/.test(s))
    return [`PASS · ${action} · ${Date.now() - start} ms (headless)`, ...lines].join('\n').slice(0, 1600)
  } finally {
    const resolved = await realpath(temp)
    if (dirname(resolved) !== '/tmp' || resolved !== temp || !/^\/tmp\/xianmen-dsh-[a-zA-Z0-9]{6}$/.test(resolved)) throw new Error('Unexpected temporary directory')
    await rm(resolved, { recursive: true, force: true })
  }
}
