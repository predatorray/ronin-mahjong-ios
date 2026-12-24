"""Makes the background music: python3 music.py <Resources>. Needs ffmpeg and a network connection.

All of it was released by its authors into the public domain (CC0). The files are downloaded, cleaned
up where that is needed, made equally loud, and compressed. Freesound asks for an account to download
originals, so its two recordings come from the high quality previews of the same sounds."""
import re
import subprocess
import sys
import tempfile
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

LOUDNESS = -20  # LUFS

# name: (file, filters)
TRACKS = {
    # "Hot Springs Town" by Kistol, https://opengameart.org/content/hot-springs-town
    # made to be repeated, so it has no fades
    'onsen': ('https://opengameart.org/sites/default/files/hot_spring_town.flac', 'anull'),
    # "Asianoriental1" by Tozan, https://opengameart.org/content/asianoriental1
    'garden': ('https://opengameart.org/sites/default/files/asianoriental1_0.ogg', 'atrim=end=102,afade=t=out:st=100:d=2'),
    # "Oriental flute" by t-man95, https://freesound.org/s/553217/
    # without the hum of the room, which is below the lowest note, and the noises at the end
    'flute': ('https://cdn.freesound.org/previews/553/553217_11107968-hq.mp3',
              'atrim=2:121.5,asetpts=PTS-STARTPTS,highpass=f=380,highpass=f=380,afade=t=in:d=0.3,afade=t=out:st=117.5:d=2,'
              'acompressor=threshold=-24dB:ratio=2:attack=50:release=600'),
    # "Self Discipline" by Tsorthan Grove, https://opengameart.org/content/self-discipline
    'dojo': ('https://opengameart.org/sites/default/files/self_discipline.flac', 'anull'),
    # "Tokyo - Festival Drums and Flute" by manuke, recorded at the Sanja Matsuri,
    # https://freesound.org/s/315888/
    'festival': ('https://cdn.freesound.org/previews/315/315888_5356267-hq.mp3',
                 'afade=t=in:d=1.5,afade=t=out:st=78.5:d=3.5'),
}

out = Path(sys.argv[1]) / 'Music'
out.mkdir(parents=True, exist_ok=True)


def ffmpeg(*args):
    p = subprocess.run(['ffmpeg', '-hide_banner', '-nostdin', '-y', *args], capture_output=True, text=True)
    if p.returncode:
        sys.exit(p.stderr)
    return p.stderr


def make(name):
    url, filters = TRACKS[name]
    with tempfile.TemporaryDirectory() as tmp:
        source = Path(tmp) / 'source'
        request = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
        with urllib.request.urlopen(request, timeout=60) as response:
            source.write_bytes(response.read())
        log = ffmpeg('-i', source, '-af', f'{filters},ebur128', '-f', 'null', '-')
        loudness = float(re.findall(r'I:\s+(-?[\d.]+) LUFS', log)[-1])
        ffmpeg('-i', source, '-map', '0:a', '-map_metadata', '-1',
               '-af', f'{filters},volume={LOUDNESS - loudness:.2f}dB,aresample=44100,alimiter=limit=0.84:level=0',
               '-c:a', 'aac', '-b:a', '96k', '-movflags', '+faststart', out / f'music_{name}.m4a')


with ThreadPoolExecutor() as pool:
    list(pool.map(make, TRACKS))
