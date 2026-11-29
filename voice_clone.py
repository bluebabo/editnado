# 내 목소리 복제 실행기 — vc.ps1 이 setup -Voice 로 깐 파이썬으로 부른다: python voice_clone.py <job.json>
# job = {"model_dir": 내려받은 모델 폴더, "ref": 기준 녹음 wav, "ref_text": 그 녹음의 글, "lines": [{"text", "out"}]}
# 마지막 줄에 JSON 한 줄: {"outs": [{"out", "seconds"}], "warnings": [...]}. 이미 있는 out 은 다시 만들지 않는다
import json, os, sys

os.environ['HF_HUB_OFFLINE'] = '1'  # 굽기는 인터넷 없이 (모델은 setup 때 받아 둠)
import numpy as np
import soundfile as sf
import torch
from qwen_tts import Qwen3TTSModel

# 모델이 마지막 음절 바로 뒤에서 멈춰 끝소리가 잘린다 (실측) → 짧은 말을 하나 더 읽혀 그 앞 쉼에서 자른다
TAIL_WORD = ' 감사합니다.'


def finish(w, sr):
    fade = int(sr * 0.06)
    w = w.copy()
    w[-fade:] *= np.linspace(1, 0, fade)
    return np.concatenate([w, np.zeros(int(sr * 0.3), dtype=w.dtype)])


def cut_before_tail(w, sr):
    # 덧붙인 말 앞의 쉼(120ms 이상)에서 자른다. 쉼이 끝 2.5초 안에 없으면 본문 안의 쉼일 수 있어 자르지 않는다
    hop = int(sr * 0.02)
    db = np.array([20 * np.log10(np.sqrt(np.mean(w[i:i + hop] ** 2)) + 1e-9) for i in range(0, len(w) - hop, hop)])
    quiet = db < db.max() - 35
    gaps, i = [], 0
    while i < len(quiet):
        if not quiet[i]:
            i += 1
            continue
        j = i
        while j < len(quiet) and quiet[j]:
            j += 1
        if j - i >= 6 and i * hop < len(w) - int(sr * 0.4):
            gaps.append((i, j))
        i = j
    if not gaps or gaps[-1][0] * hop < len(w) - int(sr * 2.5):
        return None
    a, b = gaps[-1]
    return finish(w[:a * hop + min(int(sr * 0.25), (b - a) * hop * 6 // 10)], sr)


def main(job):
    lines = [ln for ln in job['lines'] if not os.path.exists(ln['out'])]
    warnings = []
    if lines:
        model = Qwen3TTSModel.from_pretrained(job['model_dir'], device_map='cpu', dtype=torch.bfloat16)  # 이 CPU 에서 float32 의 약 2배 빠름 (실측)
        say = lambda text: model.generate_voice_clone(text=text, language='Korean', ref_audio=job['ref'], ref_text=job['ref_text'])
        for ln in lines:
            w, sr = say(ln['text'].strip() + TAIL_WORD)
            cut = cut_before_tail(w[0].astype('float32'), sr)
            if cut is None:
                warnings.append(f'끝 쉼을 못 찾아 덧붙인 말 없이 다시 만들었어요: {ln["text"][:20]}')
                w, sr = say(ln['text'])
                cut = finish(w[0].astype('float32'), sr)
            sf.write(ln['out'], cut, sr)
    outs = [{'out': ln['out'], 'seconds': round(sf.info(ln['out']).duration, 2)} for ln in job['lines']]
    return {'outs': outs, 'warnings': warnings}


if __name__ == '__main__':
    with open(sys.argv[1], encoding='utf-8-sig') as f:
        print(json.dumps(main(json.load(f)), ensure_ascii=True))
