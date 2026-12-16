#!/usr/bin/python3
"""Render an original instrumental loop and interface sounds, without game assets."""

import argparse
import hashlib
import json
import math
import os
import re
import subprocess
import sys

import numpy as np


RATE = 48000
BPM = 72
BEAT = 60 / BPM
BARS = 24
MUSIC = 'bgm_xianmen.ogg'
TAU = math.tau


def hz(degree):
    """D major pentatonic; degree 0 = D4, 5 = D5, -5 = D3."""
    octave, note = divmod(degree, 5)
    return 440 * 2 ** (octave + ((62, 64, 66, 69, 71)[note] - 69) / 12)


def ramp(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def breath(t, rng):
    # Filtered noise, with a little hollow resonance from the air column.
    air = rng.standard_normal(len(t) + 8)
    return np.convolve(air, [.1, .22, .3, .22, 0, -.22, -.3, -.22, -.1], 'valid')


def voice(kind, degree, duration, rng):
    t = np.arange(round(duration * RATE)) / RATE
    f = hz(degree) * rng.uniform(.999, 1.001)
    phase = TAU * f * t
    end = duration - t
    if kind == 'zheng':
        # A hard nail transient, dispersive string, then a gentle left-hand press.
        phase += TAU * f * (.0006 * (1 - np.exp(-45 * t))
                            + rng.uniform(.0003, .0025) * ramp((t - .14) / .28))
        y = np.zeros_like(t)
        for k, amp in enumerate((1, .49, .23, .09, .16, .08, .035, .045), 1):
            decay = (2.1 + .52 * k) * (f / 330) ** .22
            y += amp * np.sin(k * (1 + .000055 * k * k) * phase) * np.exp(-decay * t)
        y += .08 * breath(t, rng) * np.exp(-160 * t)
        return y * ramp(t / .002) * ramp(end / min(.21, duration * .5))
    if kind == 'xiao':
        vib = np.sin(TAU * rng.uniform(4.2, 5.2) * t) * ramp((t - .21) / .4)
        # Scoop up into the note, delay vibrato and relax the pitch at release.
        phase += TAU * f * (.0016 * np.exp(-27 * t) + .00014 * vib
                            - .001 * ramp((.18 - end) / .18))
        y = np.sin(phase) + .13 * np.sin(2 * phase) + .21 * np.sin(3 * phase)
        y += .045 * np.sin(4 * phase) + .035 * np.sin(5 * phase)
        y *= ramp(t / .093) * (.92 + .05 * vib + .085 * np.sin(TAU * .68 * t))
        y += (.052 + .15 * np.exp(-22 * t)) * breath(t, rng)
        return y * ramp(t / .027) * ramp(end / min(.24, duration * .46))
    if kind == 'silk':
        y = np.sin(phase) + .41 * np.sin(phase * 1.003) + .22 * np.sin(2.001 * phase)
        return y * ramp(t / .78) * ramp(end / .91)
    if kind == 'bell':
        y = np.zeros_like(t)
        for ratio, amp in ((1, 1), (1.004, .32), (2.01, .19), (2.71, .16),
                           (4.16, .065), (5.44, .036)):
            y += amp * np.sin(phase * ratio) * np.exp(-t * (1.25 + .54 * ratio))
        return y * ramp(t / .003) * ramp(end / min(.45, duration * .62))
    if kind == 'wood':
        phase += TAU * f * .003 * (1 - np.exp(-95 * t))
        y = np.sin(phase) + .41 * np.sin(2.34 * phase) + .14 * breath(t, rng)
        return y * np.exp(-36 * t) * ramp(t / .001) * ramp(end / .04)
    if kind == 'wind':
        y = breath(t, rng) + .32 * np.sin(phase * (.73 + .33 * t / duration))
        return y * np.sin(np.pi * t / duration) ** 2
    raise ValueError(kind)


class Mix:
    def __init__(self, duration, rng, loop=False):
        self.pcm = np.zeros((round(duration * RATE), 2), dtype=np.float32)
        self.loop, self.rng = loop, rng

    def add(self, kind, degree, at, length, gain, pan=0):
        wave = voice(kind, degree, length, self.rng).astype(np.float32)
        start = round(at * RATE)
        if self.loop:
            start %= len(self.pcm)
        count = min(len(wave), len(self.pcm) - start)
        for ch, level in enumerate((math.sqrt(1 - pan), math.sqrt(1 + pan))):
            self.pcm[start:start+count, ch] += wave[:count] * (gain * level)
            if self.loop and count < len(wave):
                self.pcm[:len(wave)-count, ch] += wave[count:] * (gain * level)

    def finish(self, room, peak):
        # The tail of every note and reflection wraps, not just the dry melody.
        dry = self.pcm
        mix = dry.copy()
        for i, delay in enumerate((.037, .059, .089, .128, .197, .263, .347, .489,
                                   .661, .852, 1.091, 1.437)):
            n = round(delay * RATE)
            if n >= len(mix):
                break
            tap = dry[:, ::-1] if i % 2 == 0 else dry
            gain = room * math.exp(-2.4 * delay)
            mix[n:] += tap[:-n] * gain
            if self.loop:
                mix[:n] += tap[-n:] * gain
        if self.loop:
            # Cut in the held final chord before the downbeat. Prefer a quiet
            # stereo zero crossing without inserting a gap or fading the music.
            lo, hi = len(mix) - round(.36 * RATE), len(mix) - round(.12 * RATE)
            window = mix[lo:hi]
            score = np.abs(window[1:]) + 3 * np.abs(np.diff(window, axis=0))
            cut = lo + 1 + int(score.max(axis=1).argmin())
            mix = np.roll(mix, -cut, axis=0)
        else:
            n = round(min(.095 * RATE, len(mix) * .26))
            mix[-n:] *= ramp(np.arange(n)[::-1] / n)[:, None]
        mix *= peak / np.abs(mix).max()
        return mix


# Six four-bar phrases. Each tuple is (beat, scale degree, held beats).
# The zheng answers during the rests; A returns an octave-coloured variation.
PHRASES = (
    ((4, 2, 1.4), (5.5, 3, .47), (6, 4, 1.75), (8, 3, 1.4), (9.5, 2, .5),
     (10, 1, 1.62), (12, 0, 2.7)),
    ((.5, 1, .48), (1, 2, .86), (2, 3, 1.92), (4, 4, 2.37), (6.5, 5, .49),
     (7, 4, .89), (8.5, 3, 2.77), (12, 1, .94), (13, 2, 1.96)),
    ((0, 4, 1.87), (2, 5, 1.37), (3.5, 6, .49), (4, 7, 2.5), (6.5, 6, .45),
     (7, 5, .9), (8, 4, 2.6), (11, 3, .85), (12, 2, 2.2)),
    ((1, 3, .94), (2, 4, 1.79), (4, 5, 2.22), (6.5, 4, .5), (7, 3, .76),
     (8, 2, 1.39), (9.5, 1, .45), (10, 0, 2.7)),
    ((0, 2, 1.3), (1.5, 3, .45), (2, 4, 1.84), (4, 5, 1.88), (6, 4, .84),
     (7, 3, .87), (8, 2, 2.3), (11, 1, .88), (12, 3, 2.4)),
    ((0, 4, 1.45), (1.5, 5, .48), (2, 4, 1.7), (4, 3, 2.38), (6.5, 2, .48),
     (7, 1, .88), (8, 0, 3.05)),
)


def music(rng):
    m = Mix(BARS * 4 * BEAT, rng, loop=True)
    # D, B minor, suspended A, and an open E fifth, without leading tones.
    chords = ((-5, -2, 0, 2, 3), (-6, -3, -1, 0, 2),
              (-7, -4, -2, 0, 1), (-4, -1, 1, 3, 4))
    harmony = (0, 1, 2, 0, 3, 1, 2, 0, 1, 0, 3, 1,
               2, 1, 0, 2, 0, 1, 3, 2, 1, 2, 0, 0)
    patterns = (((0, 0), (.51, 1), (1, 3), (2, 2), (2.54, 1), (3.48, 4)),
                ((0, 0), (.97, 2), (1.5, 3), (2.47, 4), (3, 2)),
                ((0, 0), (.05, 1), (.11, 2), (1.5, 4), (2, 3), (3, 1)))
    for bar, chord in enumerate(harmony):
        at = bar * 4 * BEAT
        notes = chords[chord]
        m.add('silk', notes[0], at - .3, 4 * BEAT + .95, .145, .08)
        m.add('silk', notes[1], at - .14, 4 * BEAT + .67, .083, -.27)
        pattern = patterns[int(rng.integers(len(patterns)))]
        if bar == 23:
            pattern = ((0, 0), (.07, 1), (.14, 2), (1.5, 4), (2.75, 2))
        for beat, idx in pattern:
            gain = (.51 if not idx else .325) * rng.uniform(.84, 1.09)
            m.add('zheng', notes[idx], at + beat * BEAT + rng.uniform(-.012, .012),
                  2.05, gain, -.46 + .15 * idx)
        if bar in (0, 7, 11, 15, 22):
            m.add('bell', notes[2] + 5, at + .12, 3.4, .126, .43)
        if bar in (0, 3, 7, 11, 15, 19, 22):
            for i, degree in enumerate((0, 1, 2, 3, 5)):
                m.add('zheng', degree, at + (2.56 + i * .18) * BEAT, 1.6,
                      .137 + i * .019, -.38 + .18 * i)
    for section, phrase in enumerate(PHRASES):
        for beat, degree, hold in phrase:
            m.add('xiao', degree, (16 * section + beat) * BEAT, hold * BEAT,
                  rng.uniform(.27, .315), .13)
    return m.finish(.135, .54)


# Events: instrument, pentatonic degree, start (s), duration (s), gain, pan.
EFFECTS = {
    'pray': ('祈天 · 风起、铜钟与远箫应答', 1.96, .155, [
        ('bell', -5, 0, 1.86, .53, -.15), ('wind', 0, 0, .74, .14, .1),
        ('xiao', 3, .19, .68, .32, .23), ('bell', 5, .55, 1.34, .45, -.18),
        ('bell', 8, .74, 1.11, .19, .32)]),
    'confirm': ('确认 · 木点接上行拨弦', .24, .04, [
        ('wood', 2, 0, .116, .72, 0), ('zheng', 5, .044, .19, .45, .09)]),
    'reward': ('奖励 · 五音玉磬逐级绽开', 1.05, .092, [
        ('bell', k, .079 * i, .65, .49 + .07 * i, -.36 + .18 * i)
        for i, k in enumerate((2, 3, 5, 7, 8))]),
    'cancel': ('返回 · 低木鱼双落', .27, .042, [
        ('wood', 0, 0, .16, .63, .04), ('wood', -2, .089, .17, .54, -.07)]),
    'page': ('翻页 · 纸风拂弦', .32, .025, [
        ('wind', -4, 0, .302, .28, -.21), ('zheng', -1, .1, .21, .19, .22)]),
    'upgrade': ('晋升 · 连拨扫弦后敲响双钟', 1.34, .13, [
        ('zheng', i - 3, i * .043, .43, .33, i * .12 - .45) for i in range(9)] + [
        ('bell', 0, .41, .88, .72, -.19), ('bell', 5, .416, .89, .49, .24)]),
    'collect': ('拾取 · 两枚小玉相撞', .43, .047, [
        ('bell', 7, 0, .23, .38, -.26), ('bell', 10, .063, .35, .46, .24)]),
    'notice': ('提示 · 单声清磬', .69, .078, [('bell', 3, 0, .66, .7, 0)]),
}


def render(rng):
    yield MUSIC, '云外听松 · 宗门循环配乐', music(rng)
    for name, (title, seconds, room, events) in EFFECTS.items():
        m = Mix(seconds, rng)
        for event in events:
            m.add(*event)
        yield name + '.ogg', title, m.finish(room, .38 if name == 'page' else .5)


def run(program, args, data):
    result = subprocess.run(['/usr/bin/' + program, '-v', 'error', *args], input=data,
                            capture_output=True, timeout=90)
    if result.returncode or result.stderr:
        raise RuntimeError(f'{program}: {result.stderr.decode(errors="replace").strip()}')
    return result.stdout


def db(value):
    return 20 * math.log10(max(1e-12, value))


def rms_db(pcm):
    return db(math.sqrt(float(np.mean(pcm * pcm, dtype=np.float64))))


def encode_check(name, title, pcm):
    loop = name == MUSIC
    # Short pages also let ffmpeg resolve the Vorbis pre-roll on sub-second cues.
    ogg = run('ffmpeg', ['-f', 'f32le', '-ar', str(RATE), '-ac', '2', '-i', 'pipe:0',
                         '-c:a', 'libvorbis', '-q:a', '6', '-fflags', '+bitexact',
                         '-flags:a', '+bitexact', '-page_duration', '80000', '-f', 'ogg',
                         'pipe:1'], pcm.astype('<f4', copy=False).tobytes())
    info = json.loads(run('ffprobe', ['-show_entries', 'stream=codec_name,sample_rate,channels',
                                    '-of', 'json', 'pipe:0'], ogg))['streams']
    if info != [dict(codec_name='vorbis', sample_rate=str(RATE), channels=2)]:
        raise ValueError(f'{name} 格式异常: {info}')
    data = run('ffmpeg', ['-xerror', '-i', 'pipe:0', '-f', 'f32le', 'pipe:1'], ogg)
    decoded = np.frombuffer(data, dtype='<f4').reshape(-1, 2)
    if decoded.shape != pcm.shape or not np.isfinite(decoded).all():
        raise ValueError(f'{name} 回读帧数或采样值异常')
    peak = db(float(np.abs(decoded).max()))
    rms = rms_db(decoded)
    if not (-12 <= peak <= -2 and -32 <= rms <= -11):
        raise ValueError(f'{name} 峰值或均方根电平异常: {peak:.2f}/{rms:.2f} dBFS')
    stats = dict(file=name, title=title, loop=loop, seconds=len(decoded) / RATE,
                 frames=len(decoded), sample_rate=RATE, channels=2, peak_dbfs=round(peak, 2),
                 rms_dbfs=round(rms, 2), sha256=hashlib.sha256(ogg).hexdigest())
    if loop:
        step = float(np.abs(decoded[0] - decoded[-1]).max())
        slope = float(np.abs((decoded[1] - decoded[0]) - (decoded[-1] - decoded[-2])).max())
        n = RATE // 20
        left, right = rms_db(decoded[-n:]), rms_db(decoded[:n])
        if step > .008 or slope > .01 or abs(left - right) > 6 or min(left, right) < -44:
            raise ValueError(f'循环接缝异常: {step=}, {slope=}, {left=}, {right=}')
        stats['seam'] = dict(step=round(step, 7), slope_delta=round(slope, 7),
                             rms_delta_db=round(abs(left - right), 3))
    return ogg, stats


def guide(seed, tracks):
    lines = [
        '# 浮空仙门 · 云外听松', '',
        f'种子 {seed}。原创 D 宫五声（D、E、F♯、A、B），{BPM} BPM，4/4 拍，{BARS} 小节。',
        '古筝用拨弦泛音与按弦滑音，箫用气声和迟入颤音，钟磬用非整数倍频。无外部采样。',
        'Godot：导入 Ogg Vorbis（48 kHz 立体声），仅配乐开启 Loop、Loop Offset = 0，',
        '其余一次播放。配乐尾音与反射跨界叠加，不要额外裁切或淡出。',
        '建议配乐总线先设 -10 dB，音效总线 -6 dB，为多声部并发留余量。', '',
        '| 文件 | 用途 | 秒 | 峰值 dBFS | RMS dBFS |', '|---|---|---:|---:|---:|',
    ]
    for t in tracks:
        lines.append('| {file} | {title} | {seconds:g} | {peak_dbfs} | {rms_dbfs} |'.format(**t))
    seam = tracks[0]['seam']
    lines += ['', '已回读全部 OGG，校验格式、帧数、有限采样值、峰值与 RMS。详见 manifest.json。',
              '配乐接缝：最大声道跳变量 {step}，斜率差 {slope_delta}，两侧 50 ms 电平差 '
              '{rms_delta_db} dB。'.format(**seam), '', '在项目根目录复现（需先准备绝对路径空目录）：', '',
              f'`/usr/bin/python3 -I -u tools/dsh-xianmen-studio/sound.py /绝对路径/空目录 {seed}`', '']
    return '\n'.join(lines)


def build(folder, seed):
    if os.listdir(folder):
        raise ValueError('输出目录必须为空')
    output, tracks = {}, []
    for name, title, pcm in render(np.random.default_rng(seed)):
        output[name], stats = encode_check(name, title, pcm)
        tracks.append(stats)
        print('{file}: {seconds:g}s, 峰值 {peak_dbfs} dBFS, RMS {rms_dbfs} dBFS'.format(**stats))
    manifest = dict(seed=seed, codec='vorbis', bpm=BPM, bars=BARS, tracks=tracks)
    output['manifest.json'] = (json.dumps(manifest, ensure_ascii=False, indent=2) + '\n').encode()
    output['README.md'] = guide(seed, tracks).encode()
    # Validate the entire set first. Never truncate or follow an existing file.
    for name, data in output.items():
        fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644, dir_fd=folder)
        with os.fdopen(fd, 'wb') as stream:
            stream.write(data)
    print(f'已生成并校验 1 首循环配乐 {MUSIC}、{len(EFFECTS)} 款音效（pray.ogg、confirm.ogg、reward.ogg 等），见 README.md。')


def main():
    parser = argparse.ArgumentParser(description='生成浮空仙门配乐和音效（需系统 numpy、ffmpeg、ffprobe）')
    parser.add_argument('output', help='已存在的空目录，须为绝对路径')
    parser.add_argument('seed', nargs='?', default='2026', help='整数种子 0–999999，默认 2026')
    args = parser.parse_args()
    if not os.path.isabs(args.output):
        parser.error('输出目录必须是绝对路径')
    if not re.fullmatch(r'[0-9]{1,6}', args.seed):
        parser.error('种子应为 0–999999 的整数')
    folder = os.open(os.path.normpath(args.output), os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        build(folder, int(args.seed))
    finally:
        os.close(folder)


if __name__ == '__main__':
    try:
        main()
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as exc:
        sys.exit(f'音频生成失败：{exc}')
