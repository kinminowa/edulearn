"""Generate source-matched Gabay clips through a separately installed VoiceStudio.

Uses only the local HTTP API; no VoiceStudio code or model is embedded in Flutter.
OmniVoice clips are noncommercial prototypes, pending voice/language review.
Run from student_app: python tools/generate_gabay_narration.py --limit 1
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import urllib.request
import wave

ROOT = Path(__file__).resolve().parents[1]


def requests_for_lessons(catalog, translations):
    for track in catalog['tracks']:
        for venue in track['markahan']['venues']:
            for day in venue['days']:
                source = day['gabay']['reading']
                row = translations['lessons'].get(day['id'])
                if not row or row['sourceReading'] != source:
                    continue
                yield day['id'], 'fil-PH', f"{day['title']}. {source}", 'fil'
                for locale, script in [('zh-CN', 'zh-Hans'), ('zh-TW', 'zh-Hant')]:
                    translated = row[script]
                    text = f"{translated['title']}。{translated['explanation']}"
                    yield day['id'], locale, text, 'zh'


def validate_wave(data):
    with wave.open(io.BytesIO(data)) as audio:
        duration = audio.getnframes() / audio.getframerate()
        if duration < .3 or audio.getnchannels() not in (1, 2):
            raise ValueError('VoiceStudio returned empty/invalid audio')
        return duration


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--url', default='http://127.0.0.1:3900')
    parser.add_argument('--limit', type=int, default=1, help='Maximum lessons; 0 means all')
    parser.add_argument('--grade', type=int, default=6)
    parser.add_argument('--voice', default='default')
    args = parser.parse_args()
    if not args.url.startswith(('http://127.0.0.1:', 'http://localhost:')):
        parser.error('Use a local VoiceStudio backend for this offline workflow')
    with urllib.request.urlopen(args.url + '/health', timeout=10) as response:
        json.load(response)
    with urllib.request.urlopen(args.url + '/openapi.json', timeout=10) as response:
        schema = json.load(response)
    if '/v1/audio/speech' not in schema['paths']:
        raise ValueError('The installed VoiceStudio does not expose the expected speech API')
    catalog = json.loads((ROOT / 'assets/village/grade_quests.json').read_text(encoding='utf8'))
    catalog['tracks'] = [t for t in catalog['tracks'] if t['gradeLevel'] == args.grade]
    translations = json.loads((ROOT / 'assets/village/gabay_translations.json').read_text(encoding='utf8'))
    manifest_path = ROOT / 'assets/audio/gabay/narrations.json'
    manifest = json.loads(manifest_path.read_text(encoding='utf8'))
    selected = []
    for item in requests_for_lessons(catalog, translations):
        if item[0] not in selected:
            if args.limit and len(selected) >= args.limit:
                break
            selected.append(item[0])
        day_id, locale, text, language = item
        if len(text) > 4096:
            raise ValueError(f'{day_id}: split this long narration before generation')
        if any(c['locale'] == locale and c['text'] == text for c in manifest['clips']):
            print('Already generated:', day_id, locale, flush=True)
            continue
        payload = {'model': 'omnivoice', 'voice': args.voice, 'input': text,
                   'language': language, 'response_format': 'wav', 'seed': 2026,
                   'instruct': 'female, warm', 'num_step': 16}
        print('Generating:', day_id, locale, flush=True)
        request = urllib.request.Request(args.url + '/v1/audio/speech',
            data=json.dumps(payload, ensure_ascii=False).encode('utf8'),
            headers={'Content-Type': 'application/json'})
        with urllib.request.urlopen(request, timeout=1800) as response:
            data = response.read()
        duration = validate_wave(data)
        digest = hashlib.sha256((locale + '\n' + text).encode('utf8')).hexdigest()
        name = f'gabay-{digest[:20]}.wav'
        (manifest_path.parent / name).write_bytes(data)
        manifest['clips'] = [c for c in manifest['clips'] if not (c['dayId'] == day_id and c['locale'] == locale)]
        manifest['clips'].append({'dayId': day_id, 'locale': locale, 'text': text,
            'asset': 'audio/gabay/' + name, 'seconds': round(duration, 2),
            'sha256': hashlib.sha256(data).hexdigest(), 'engine': 'VoiceStudio/OmniVoice',
            'reviewStatus': 'pronunciation-review-pending', 'distribution': 'noncommercial-prototype'})
        temp = manifest_path.with_suffix('.tmp')
        temp.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf8')
        temp.replace(manifest_path)
        print('Saved:', name, round(duration, 2), 'seconds', flush=True)


if __name__ == '__main__':
    main()
