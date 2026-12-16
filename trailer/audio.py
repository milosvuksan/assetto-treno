"""Original score and effects for the 80 s Assetto Treno cut.

Run python trailer/audio.py [output.wav]. Only NumPy is required.
All times are seconds. At 120 BPM, each 4/4 bar runs for two seconds.
"""
import sys
import wave
from pathlib import Path

import numpy as np

RATE = 48000
LENGTH = 80
SAMPLES = LENGTH * RATE
rng = np.random.default_rng(787)
tau = 2 * np.pi
sin, exp = np.sin, np.exp
drums, synth, fx, room = [np.zeros((SAMPLES, 2), np.float32) for _ in range(4)]
duck = np.ones(SAMPLES, np.float32)


def clock(duration):
    return np.arange(round(duration * RATE)) / RATE


def env(t, attack=.005, release=.04):
    return np.clip(np.minimum(t / attack, (t[-1] - t) / release), 0, 1)


def hz(midi):
    return 440 * 2 ** ((midi - 69) / 12)


def phase(f):
    return np.cumsum(f) * (tau / RATE)


def noise(t, lo, hi, order=2):
    # Independent zero-phase, band-limited noise for each instrument and impact.
    n = len(t)
    freqs = np.fft.rfftfreq(n, 1 / RATE)
    curve = 1 / np.sqrt(1 + (freqs / hi) ** (2 * order))
    if lo:
        curve /= np.sqrt(1 + (lo / (freqs + .01)) ** (2 * order))
    z = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * curve, n)
    return z / z.std()


def play(bus, at, sound, gain=1, pan=0, send=0):
    start = round(RATE * at)
    stop = min(start + len(sound), SAMPLES)
    if start >= stop:
        return
    for channel, side in enumerate((-1, 1)):
        x = sound * gain * np.sqrt(1 + side * pan)
        bus[start:stop, channel] += x[:stop-start]
        if send:
            room[start:stop, channel] += send * x[:stop-start]


def echoes(at, wave, gain, pan=0, repeats=3):
    play(synth, at, wave, gain, pan, .16)
    for i in range(1, repeats + 1):
        play(synth, at + i * .375, wave, gain * .48 ** i, (-1) ** i * .75, .10)


def kick(at, gain=1):
    t = clock(.48)
    p = phase(46.25 + 96 * exp(-45*t) + 350 * exp(-430*t))
    body = np.tanh(1.45 * sin(p)) * exp(-6.6 * t)
    snap = .21 * noise(t, 1200, 6700) * exp(-220*t)
    play(drums, at, (body + snap) * env(t, .0004, .065), gain)
    pump = 1 - np.minimum(t / .004, 1) * .86 * exp(-12*np.maximum(t-.054, 0))
    region = duck[round(at*RATE):round(at*RATE)+len(t)]
    np.minimum(region, pump[:len(region)], out=region)


def snare(at, gain=1):
    t = clock(.42)
    p = phase(188 + 108 * exp(-55*t))
    body = (.7 * sin(p) + .22 * sin(p*1.52)) * exp(-22*t)
    wire = noise(t, 810, 9000) * (.31 * exp(-12*t) + .35 * exp(-85*t))
    play(drums, at, np.tanh(body + wire) * env(t, .0006), gain, 0, .28)
    for j in range(3):
        r = clock(.25)
        clap = noise(r, 970, 3400) * exp(-r * (45 if j < 2 else 18)) * env(r, .0007)
        play(drums, at + j * .009, clap, gain*.105, (.6, -.6, .3)[j], .28)


def hat(at, gain, opened=False):
    t = clock(.32 if opened else .10)
    x = noise(t, 7250, 12300, 4) + .32 * noise(t, 3200, 8000)
    play(drums, at, x * exp((-12 if opened else -54)*t) * env(t, .0006, .02),
         gain, rng.uniform(-.55, .55), .08)


def crash(at, gain=.09):
    t = clock(2.0)
    for side in [-1, 1]:
        x = noise(t, 5800, 14000) + .46 * noise(t, 2400, 6100)
        play(drums, at, x * exp(-2.7*t) * env(t, .004), gain, .82*side, .17)


def rhythm(at, mode, fill=False):
    if mode == 'drive':
        kicks = (0, .5, 1, 1.5)
    elif mode == 'break':
        kicks = (0, .375, .875, 1.25, 1.75)
    else:
        kicks = (0, .75, 1.375)
    for dt in kicks:
        kick(at+dt, .96 if dt % .5 == 0 else .78)
    for dt in ([1] if mode == 'half' else [.5, 1.5]):
        snare(at+dt, .82 if mode == 'drive' else .95)
    for i in range(16):
        if i % 2 == 1 and mode == 'half':
            continue
        hat(at+i*.125 + .008*(i % 2), (.039, .028, .069, .025)[i % 4] * rng.uniform(.8, 1.1),
            i % 4 == 2 and mode != 'half')
    if fill:
        for dt in (1.625, 1.75, 1.875, 1.9375):
            snare(at+dt, .32 + .8*(dt-1.625))


def bass(at, note, length, gain=1, bend=0):
    t = clock(length)
    f = hz(note)
    p = phase(f * (1 + .26*exp(-150*t)) * 2**(bend/12 * np.clip(1-t/.095, 0, 1)))
    sub = sin(p) * .32
    # Driven, resonant upper voice for speakers that cannot reproduce the sub.
    rasp = np.tanh(2.1*sin(2*p + .48*sin(p)*exp(-11*t)) +
                   .93*sin(3*p) + .4*sin(4*p+.12) + .6*sin(7*p)*exp(-10*t))
    sound = (sub + .235*rasp + .095*sin(6*p)*exp(-23*t)) * env(t, .004, .036)
    play(synth, at, sound, gain)


def pulse(at, note, length, gain, pan=0, bright=1, delay=True):
    t = clock(length)
    # Harmonic decay shortens towards the top, like a closing low-pass filter.
    p = tau * hz(note) * t
    x = np.zeros_like(t)
    for k in range(1, 11):
        x += (sin(p*k) + .84*sin(p*k*1.004)) * exp(-t*(2.9 + .9*k/bright)) / k**.92
    x = np.tanh(.68*x) * env(t, .004, .06)
    if delay:
        echoes(at, x, gain, pan)
    else:
        play(synth, at, x, gain, pan, .1)


def pad(at, notes, length, gain, attack=.25, bright=.45):
    t = clock(length)
    for n, note in enumerate(notes):
        for detune in (-1, 1):
            p = tau * hz(note) * (1 + detune*.0037) * t + rng.random()*tau
            p += .08 * sin(tau * (4.2+.2*n) * t)
            sound = sin(p)
            for k in range(2, 9):
                sound += bright * sin(k*p) * (1.55 / k)
            play(synth, at, sound * env(t, attack, min(length*.4, .45)), gain,
                 detune*.78, .25)


def lead(at, note, length, gain, slide=0):
    t = clock(length)
    f = hz(note) * 2**((slide * exp(-t*38) + .11*sin(tau*5.3*t)*np.clip((t-.08)*5,0,1))/12)
    p = phase(f)
    for side in [-1, 1]:
        x = np.zeros_like(t)
        for k in range(1, 12):
            x += (sin(k*p*(1+side*.004)) + .46*sin(k*p*(1-side*.008))) / k**1.18
        x += .28 * sin(p/2)
        x = np.tanh(1.2*x) * env(t, .016, .072) * (.68 + .32*exp(-9*t))
        echoes(at, x, gain, side*.77, 2)


# F# minor. The motif uses the same open fifth as the two-tone warning horn.
chords = [
    (30, [49, 54, 57, 61], [66, 73, 76, 73, 69, 73, 68, 73]),
    (26, [50, 54, 57, 61], [66, 73, 74, 73, 69, 73, 66, 69]),
    (33, [49, 52, 57, 64], [69, 73, 76, 73, 69, 73, 68, 73]),
    (28, [47, 52, 56, 59], [68, 71, 76, 71, 68, 71, 64, 68]),
]


def bar(at, idx, mode, lift=0, fill=False):
    root, harmony, riff = chords[idx]
    rhythm(at, mode, fill)
    pad(at, harmony, 2.24, .027 + lift*.011, .095, .32 + lift*.41)
    pattern = [(0,.35,0), (.375,.31,0), (.75,.22,12), (1,.34,0), (1.375,.22,7), (1.625,.35,0)]
    if mode == 'half':
        pattern = [(0,.64,0), (.75,.21,12), (1.125,.54,0), (1.75,.23,7)]
    elif mode == 'drive':
        pattern = [(0,.47,0), (.5,.34,0), (.875,.115,12), (1,.48,0), (1.5,.23,0), (1.75,.23,12)]
    for dt, length, interval in pattern:
        bass(at+dt, root+interval, length, .87 if interval == 0 else .68, -2 if dt==0 else 0)
    for i, note in enumerate(riff):
        pulse(at+i*.25, note-12, .31, .175 if i % 2 else .135, .36*(-1)**i, 1+lift)
        if lift > .6:
            pulse(at+i*.25+.125, note, .15, .058, .4*(-1)**(i+1), .85, False)


def hook(at, high=False):
    line = [
        (0, 73, .62), (.75, 71, .23), (1, 69, .36), (1.375, 68, .29),
        (1.75, 66, .99), (3, 69, .43), (3.5, 71, .42),
        (4, 73, .61), (4.75, 76, .64), (5.5, 73, .39),
        (6, 71, .7), (6.75, 68, .44), (7.25, 71, .58)
    ]
    if high:
        line[-3:] = [(6, 80, .58), (6.75, 76, .37), (7.125, 71, .34), (7.5, 68, .25)]
    previous = 71
    for dt, note, length in line:
        lead(at+dt, note, length, .146 if high else .139, previous-note)
        previous = note


def sweep(at, length, gain, rise=True):
    t = clock(length)
    u = t/length if rise else 1-t/length
    for pan in [-.82, .82]:
        x = noise(t, 210, 1240) + u**2 * .58 * noise(t, 1000, 9700)
        play(fx, at, x*u**3 * env(t, .012, .018), gain, pan, .26)


def boom(at, gain=1, length=2.2):
    t = clock(length)
    p = phase(30 + 46*exp(-3*t) + 165*exp(-55*t))
    tail = sin(p) + .35 * sin(2*p) + .5 * noise(t,34,95)
    play(fx, at, np.tanh(tail) * exp(-2.8*t/length) * env(t, .002,.22), gain, 0, .09)
    for pan in [-.76, .76]:
        punch = .43*noise(t, 100, 700)*exp(-9*t) + .34*noise(t, 700, 4500)*exp(-30*t)
        play(fx, at, punch * env(t,.001), gain, pan, .65)


def horn(at, length, gain=1, pitch=1, pan=0):
    t = clock(length)
    for i, note in enumerate((66, 73)):
        f = pitch * hz(note) * (1 - .067*exp(-47*t) - .032*exp(-43*(length-t)))
        p = phase(f * (1+.002*sin(tau*4.3*t) + .003*noise(t, 1, 14)))
        x = sin(p) + .59*sin(2*p-.4) + .36*sin(3*p+1.1) + .23*sin(4*p) + .18*sin(5*p)
        x = np.tanh(.92*x) * (.94 + .055*noise(t, 2, 25))
        x += .05*noise(t, 560, 3800)
        play(fx, at+.019*i, x*env(t,.04,.067), gain*(.258-.074*i), pan, .47)
        play(fx, at+.268, x*env(t,.04,.073), gain*.038, -.67, .40)


def engines():
    # Independent firing orders, load cut at gear changes, wind and Doppler.
    t = clock(10.08)
    for shift, pan in [(0,-.31), (.30,.6), (.79,-.79)]:
        pos = t-shift
        revs = np.interp(pos, [0,1.55,1.68,3.45,3.58,5.92,6.09,9.93,10.08],
                         [415,665,468,660,512,679,557,671,386]) * (1-.1*shift)
        load = 1
        for change in (1.55, 3.45, 5.92):
            load = load*(1-.83*exp(-((pos-change-.06)/.065)**2))
            pop = clock(.17)
            play(fx, change+shift, .20*noise(pop, 89, 890)*exp(-33*pop)*env(pop,.001), 1, pan, .24)
        p = phase(revs * (1+.003*noise(t,1,24)))
        x = .61*sin(p) + .55*sin(p*.5) + .34*sin(2*p) + .22*sin(3*p) + .27*sin(.25*p)
        x += .27*noise(t, 130, 700) + .11*noise(t, 510, 4800)
        play(fx, 0, np.tanh(x)*load*env(t,.07,.19), .20 if shift==0 else .113, pan, .18)
    for i, at in enumerate((4, 6, 8, 9.48)):
        t = clock(2.45 if at<9 else 1.78)
        u = t-1.18
        direction = u/np.hypot(u, .16)
        p = phase((622-24*i)*(1-.18*direction)*(1+.003*noise(t, 2, 24)))
        x = .78*sin(p)+.33*sin(2*p)+.24*sin(3*p)+.46*sin(.5*p)+.31*sin(.25*p)
        x = np.tanh(x) + .4*noise(t, 107, 850)+.18*noise(t, 600, 6300)
        play(fx, at-1.18, x*env(t,.07,.24)/np.hypot(1, u*4), .36, direction*.82*(-1)**i, .16)


def train(at, length, gain, cab=False):
    t = clock(length)
    # Wheel pairs at a fixed joint, periodic traction whine, track wash.
    f = 184 + 12*sin(t*.6) + .7 * noise(t, 1, 8)
    p = phase(f)
    wind = noise(t, 43, 195) + .54*noise(t, 240, 1020) + .26*noise(t, 1200, 6000)
    wind += (.58*sin(p) + .4*sin(2*p) + .22*sin(4*p))*(1+.18*sin(13*t))
    play(fx, at, wind*env(t,.2,.45), gain*.114, 0, .21)
    dt = .07
    while dt < length-.21:
        for double in (0,.066):
            r = clock(.21)
            x = noise(r, 85, 490) + .63*noise(r, 580, 3500)
            x = np.tanh(x + .68*sin(tau*236*r) + .49*sin(tau*972*r))
            play(fx, at+dt+double, x*exp(-24*r)*env(r,.0015),
                 gain*(.30 if double else .39), .38 if double else -.34, .2)
        dt += .499 if cab else .407


def rush(at, gain):
    t = clock(3.06)
    u = t-1.25
    direction = u/np.hypot(u,.23)
    p = phase(189*(1-.13*direction))
    x = .43*sin(p) + .19*sin(3*p) + .12*sin(6*p)
    x += noise(t,61,480) + .55*noise(t,460,2400) + .22*noise(t,2000,7400)
    play(fx, at-1.25, np.tanh(x)*env(t,.21,.59)/np.hypot(1,u*2.94), gain*.72, direction*.9, .25)


def smash(at, gain, pan):
    t = clock(.82)
    # Low crush, chattering sheet metal, short resonant fragments.
    crunch = noise(t, 132, 670) * (.9+.32*noise(t, 18, 61))
    crunch += .72*noise(t, 730, 7300) * exp(-4*t)
    resonant = sum(sin(tau*f*t) for f in rng.uniform(300, 2010, 6))
    x = np.tanh(crunch + .16*resonant)
    play(fx, at, x*exp(-6*t)*env(t, .002), gain, pan, .42)
    for _ in range(21):
        r = clock(.18)
        p = tau*r*rng.uniform(1250,5900)
        fragment = sin(p)+.43*sin(p*1.52)+.22*noise(r, 1600, 7400)
        play(fx, at+rng.exponential(.205), fragment*exp(-rng.uniform(26,71)*r)*env(r,.001),
             gain*rng.uniform(.044,.157), rng.uniform(-.95,.95), .28)


def build(at, length):
    t = clock(length)
    p = phase(hz(42) * 2**(3*t/length))
    x = sin(p) + .47*sin(2*p) + .35*sin(3*p)
    play(synth, at, x*(t/length)**1.9*env(t,.2,.04), .136, 0, .24)
    sweep(at, length, .161)
    dt = 0
    while dt < length-.19:
        snare(at+dt, .16+.47*(dt/length)**2)
        dt += .5 if dt<length-2 else .25 if dt<length-1 else .125 if dt<length-.5 else .0625


def compose():
    engines()
    crash(0)
    for at in range(0, 10, 2):
        rhythm(at, 'half' if at<4 else 'break')
        for dt, key in [(0,30),(.75,30),(1.25,33),(1.63,28)]:
            bass(at+dt, key, .55 if dt==0 else .285, .87)
        if at>=4:
            for i,note in enumerate([54,61,64,61,54,61,57,56]):
                pulse(at+i*.25, note, .21, .15, .34*(-1)**i, .7, at<8)
    sweep(8,2,.119)
    boom(10,.56,1.45)
    pad(10,[42,49,56],4.31,.032,.56)
    horn(12.5,.74,.84, .99, .17)
    boom(14,.8)
    rush(14,.55)
    train(14,4.09,.83)
    build(14,3.86)
    for at in (14,15,16,16.5,17,17.25,17.5):
        kick(at)
        bass(at,30,.22)
    for i,dt in enumerate([0,.19,.47,.79,1.04,1.37,1.85,2.43,2.65,3.06,3.66,4.18,4.56]):
        smash(18+dt, .94 if i==0 else rng.uniform(.41,.73), rng.uniform(-.74,.74))
    boom(18,1.36)
    boom(20.44,.85)
    boom(22.18,.68,1.24)
    crash(18,.137)
    sweep(18,2.85,.155,False)
    for at in [18,20,22]:
        kick(at,1.13)
        bass(at,30,.85,1.12,9)
        pad(at,[42,49,54,57],1.1,.051,.016,.86)
    train(18,5.09,.67)
    horn(24,.245,.91)
    horn(24.40,.65,1.02)
    kick(24)
    sweep(24.97,1.03,.148)
    for at in [26,34,42,54,58,66]:
        crash(at)
    for at,level in [(26,.67),(34,.62),(42,.72),(48,.59),(58,.77),(66,.67),(74,.78)]:
        rush(at,level)
    train(26,8,.46)
    train(36,12,.4)
    train(48,6.25,.92,True)
    train(58,15.72,.42)
    for idx in range(4):
        bar(26+idx*2,idx,'break', .36, idx==3)
        bar(34+idx*2,idx,'drive', .75, idx==3)
        bar(58+idx*2,idx,'break', .83, idx==3)
        bar(66+idx*2,idx,'drive', 1, idx==3)
    hook(34)
    hook(58)
    hook(66,True)
    for idx in range(3):
        bar(42+idx*2,[1,2,3][idx],'half', .46)
    sweep(46,2,.10)
    boom(48,.51,1.41)
    for at, idx in [(48,0),(50,1),(52,3)]:
        _, harmony, riff = chords[idx]
        pad(at,harmony,2.55,.043,.52)
        for i,note in enumerate(riff[::2]):
            pulse(at+i*.50,note,.43,.145,.18*(-1)**i,.49)
    pad(54,[47,52,56,59],3.89,.044,.57,.85)
    build(54,3.79)
    for i in range(7):
        kick(54+.5*i,.84)
        bass(54+.5*i,28,.43,.69)
    for i in range(15):
        pulse(54+.25*i, [64,68,71,76][i%4], .33, .157,.27*(-1)**i,.85,i<13)
    sweep(64,2,.11)
    sweep(72,1.96,.125)
    boom(74,1.12,3.22)
    kick(74,1.16)
    crash(74,.13)
    bass(74,30,1.23,.96,12)
    pad(74,[42,49,54,57,61],3.2,.058,.043,.92)
    horn(76,.31,.89)
    horn(76.53,1.02,.94)
    sweep(76.51,2.92,.069,False)


def reverb():
    # Diffuse stereo early reflections and an exponentially decaying space.
    t = clock(2.4)
    result = np.zeros_like(room)
    n = 1 << (SAMPLES + len(t) - 1).bit_length()
    for ch in range(2):
        ir = (noise(t, 180, 5100) + noise(t, 330, 1820)) * exp(-2.96*t) * env(t,.041,.11)
        ir[:round(.016*RATE)] = 0
        ir /= np.linalg.norm(ir)
        for delay, level in [(.022,.36),(.067,.28),(.149,.24),(.339,.18)]:
            ir[round((delay+rng.uniform(0,.012))*RATE)] += level
        source = room[:,ch]*.82 + room[:,1-ch]*.18
        result[:,ch] = np.fft.irfft(np.fft.rfft(source,n)*np.fft.rfft(ir.astype('f'),n),n)[:SAMPLES]
    return result


def render(path):
    compose()
    synth[:] *= duck[:,None]
    mix = drums*.84 + synth + fx*.89 + reverb()*.57
    # Widen stereo detail while keeping the kick, sub and lead centered.
    side = (mix[:,0]-mix[:,1])*.19
    mix[:,0] += side
    mix[:,1] -= side
    # Gentle bus compression measured on 10 ms blocks, with look-ahead.
    frames = mix.reshape(-1, RATE//100, 2)
    levels = np.sqrt(np.mean(frames**2, axis=(1,2)))
    smooth = np.convolve(levels, np.ones(15)/15, mode='same')
    gain = np.minimum(1, (.28/np.maximum(smooth,.001))**.60)
    gain = np.convolve(np.pad(gain,(12,12),mode='edge'),np.ones(25)/25,mode='valid')
    mix *= np.interp(np.arange(len(mix)), np.arange(len(gain))*480, gain)[:,None]
    mix = .82 * np.tanh(mix * .82)
    t = clock(LENGTH)
    # Pull back during the question and in the cab. Cut the risers just
    # before both drops so the first hit gets a clean attack.
    levels = np.interp(t, [0, 9.8, 10.24, 12.36, 12.5, 14, 17.72, 17.88,
                           17.991, 18, 19.6, 23.2, 24, 26, 42, 47.82, 48.4,
                           53.9, 54.6, 57.7, 57.86, 57.989, 58, 66, 74, 76, 80],
                       [.91,.91,.72,.72,.91,.91,.94,.03,.03,1,1,.84,.94,
                        .92,.92,.90,.65,.65,.86,.98,.08,.08,.96,.97,.99,.88,.88])
    mix *= (env(t,.004,1.38)*levels)[:,None]
    for i in range(0,LENGTH,2):
        block = slice(i*RATE,(i+2)*RATE)
        levels = [10*np.log10(np.mean(x[block]**2)+1e-12) for x in (drums,synth,fx,mix)]
        print('%2ds   drums %5.1f   music %5.1f   FX %5.1f   mix %5.1f dB' % (i,*levels))
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path),'wb') as out:
        out.setparams((2,2,RATE,SAMPLES,'NONE',''))
        out.writeframes(np.rint(mix*32767).astype('<i2').tobytes())


if __name__ == '__main__':
    render(Path(sys.argv[1] if len(sys.argv)>1 else '/tmp/treno-cut/score.wav'))
