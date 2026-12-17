"""모델·마이크 없이 발행 옵션의 필수 수신기와 ASR별 정책을 검사한다."""
import subprocess
import sys

binary = sys.argv[1]
base = [binary, "--sensevoice-dir", "unused", "--vad-model", "unused", "--wav", "unused"]
cases = [
    (["--publish"], "publication requires receiver"),
    (["--min-score", "0.7", "--min-score-raise", "0.7"], "SenseVoice does not provide Whisper quality scores"),
    (["--fallback-model", "unused"], "SenseVoice does not provide Whisper quality scores"),
    (["--model", "unused"], "exactly one ASR model"),
    (["--pulse-source", "unused"], "exactly one input mode"),
    (["--capture-raw", "unused.raw"], "capture-raw requires live PulseAudio input"),
    # Silero 갇힘 대응 옵션은 범위 밖 값을 모델을 읽기 전에 거부한다.
    (["--vad-stuck-reset-ms", "3000"], "VAD stuck reset must be a multiple of 32 ms in [0,60000]"),
    (["--vad-stuck-reset-ms", "60032"], "VAD stuck reset must be a multiple of 32 ms in [0,60000]"),
    (["--vad-stuck-reset-ms", "-32"], "VAD stuck reset must be a multiple of 32 ms in [0,60000]"),
    (["--vad-stuck-prob", "0"], "VAD stuck probability must be in (0,1)"),
    (["--vad-stuck-prob", "1"], "VAD stuck probability must be in (0,1)"),
    (["--vad-stuck-prob", "0.1x"], "VAD stuck probability must be in (0,1)"),
    (["--vad-prime-after-reset", "9"], "VAD prime-after-reset must be an integer in [0,8]"),
    (["--vad-prime-after-reset", "-1"], "VAD prime-after-reset must be an integer in [0,8]"),
    (["--vad-prime-after-reset", "1x"], "VAD prime-after-reset must be an integer in [0,8]"),
    # 부스 옵션은 범위 밖 값과 맞지 않는 조합을 모델을 읽기 전에 거부한다.
    (["--asr-split-overlap-ms", "1000"], "asr split overlap must be a multiple of 32 ms in [0,1984]"),
    (["--asr-split-overlap-ms", "2016"], "asr split overlap must be a multiple of 32 ms in [0,1984]"),
    (["--asr-max-age-ms", "999"], "asr max age must be an integer in [1000,5000] ms"),
    (["--asr-max-age-ms", "5001"], "asr max age must be an integer in [1000,5000] ms"),
    (["--asr-max-age-ms", "3000"], "asr-max-age-ms requires asr-async"),
    (["--asr-async", "--asr-split-overlap-ms", "992"], "asr-split-overlap requires asr-async and vad-split-long"),
    (["--vad-split-long", "--asr-split-overlap-ms", "992"], "asr-split-overlap requires asr-async and vad-split-long"),
]
for extra, expected in cases:
    result = subprocess.run(base + extra, capture_output=True, text=True, timeout=5)
    assert result.returncode == 1, (extra, result)
    assert expected in result.stderr, (extra, result.stderr)
    assert "model_loaded" not in result.stdout and "capture_ready" not in result.stdout
# Whisper 경로에서는 부스 옵션을 거부한다(토큰 시각·작업 스레드는 SenseVoice 전용).
whisper = [binary, "--model", "unused", "--vad-model", "unused", "--wav", "unused"]
for extra, expected in [(["--vad-split-long"], "vad-split-long requires SenseVoice token times"),
                        (["--asr-async"], "asr-async requires SenseVoice")]:
    result = subprocess.run(whisper + extra, capture_output=True, text=True, timeout=5)
    assert result.returncode == 1 and expected in result.stderr, (extra, result.stderr)
    assert "model_loaded" not in result.stdout
booth = subprocess.run(base + ["--vad-split-long", "--asr-async", "--asr-split-overlap-ms", "992",
                               "--asr-max-age-ms", "3000"], capture_output=True, text=True, timeout=5)
assert booth.returncode == 1, booth
assert ("SenseVoice support was not enabled" in booth.stderr or
        "Silero VAD model loading failed" in booth.stderr), booth.stderr
# 허용 범위의 갇힘 대응 옵션은 옵션 검사를 지나 모델 확인에서 멈춘다.
accepted = subprocess.run(base + ["--vad-keep-state-after-asr", "--vad-stuck-reset-ms", "2976",
                                  "--vad-stuck-prob", "0.1", "--vad-prime-after-reset", "1"],
                          capture_output=True, text=True, timeout=5)
assert accepted.returncode == 1, accepted
assert ("SenseVoice support was not enabled" in accepted.stderr or
        "Silero VAD model loading failed" in accepted.stderr), accepted.stderr
print(f"asr_option_checks={len(cases) + 4} failures=0")
