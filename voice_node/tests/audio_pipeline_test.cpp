#include "audio_pipeline.h"

#include <cmath>
#include <functional>
#include <iostream>
#include <limits>
#include <stdexcept>
#include <string>
#include <vector>

using namespace hoodseek::voice;

int main() {
  int checks = 0;
  int failures = 0;
  const auto check = [&](bool ok, const char* label) {
    ++checks;
    if (!ok) { ++failures; std::cerr << "FAIL: " << label << '\n'; }
  };
  AudioFrame zero{};
  check(kEndSilenceFrames * kFrameSamples * 1000 / kSampleRate == 544,
        "shared VAD completion and publication age baseline");
  AudioFrame voice{};
  voice.fill(0.1f);
  check(std::isinf(frame_dbfs(zero)) && frame_dbfs(zero) < 0, "digital silence");
  check(std::abs(frame_dbfs(voice) + 20) < 0.001, "RMS dBFS");
  SpeechVad silence;
  for (int i = 0; i < 500; ++i) check(!silence.push(zero, 0.f), "no silence segment");
  SpeechVad short_sound;
  for (int i = 0; i < kStartVoiceFrames - 1; ++i) check(!short_sound.push(voice, .9f), "short sound");
  for (int i = 0; i < kEndSilenceFrames; ++i) check(!short_sound.push(zero, 0.f), "short sound discarded");

  SpeechVad vad;
  for (int i = 0; i < 60; ++i) check(!vad.push(zero, 0.f), "idle");
  for (int i = 0; i < 20; ++i) check(!vad.push(voice, .9f), "voice waits for end");
  for (int i = 0; i < kEndSilenceFrames - 1; ++i) check(!vad.push(zero, 0.f), "less than shared end wait is not end");
  const auto complete = vad.push(zero, 0.f);
  check(complete && !complete->too_long, "shared end wait");
  check(complete && complete->samples.size() == (kPrerollFrames + 20 + kEndSilenceFrames) * kFrameSamples, "preroll retained");
  if (complete) {
    int voiced_samples = 0;
    for (const auto sample : complete->samples) if (sample != 0) ++voiced_samples;
    check(voiced_samples == 20 * kFrameSamples, "onset voice retained");
  }
  SpeechVad delayed_onset;
  for (int i = 0; i < 50; ++i) delayed_onset.push(zero, 0.f);
  for (int i = 0; i < 3; ++i) delayed_onset.push(voice, .9f);  // 짧은 활성 단어
  for (int i = 0; i < 20; ++i) delayed_onset.push(zero, 0.f);  // 단어 사이 휴지
  for (int i = 0; i < 20; ++i) delayed_onset.push(voice, .9f);
  for (int i = 0; i < kEndSilenceFrames - 1; ++i) delayed_onset.push(zero, 0.f);
  const auto delayed = delayed_onset.push(zero, 0.f);
  int preserved = 0;
  if (delayed) for (const auto sample : delayed->samples) if (sample != 0) ++preserved;
  check(delayed && preserved == 23 * kFrameSamples, "short wake word before delayed onset");
  for (int utterance = 0; utterance < 2; ++utterance) {
    for (int i = 0; i < 15; ++i) check(!vad.push(voice, .9f), "next utterance onset");
    for (int i = 0; i < kEndSilenceFrames - 1; ++i) check(!vad.push(zero, 0.f), "next utterance tail");
    check(vad.push(zero, 0.f).has_value(), "next utterance completed");
  }
  // Pre-roll and terminal silence must not consume the four-second speech span.
  SpeechVad almost_four_seconds;
  for (int i = 0; i < 60; ++i) almost_four_seconds.push(zero, 0.f);
  for (int i = 0; i < 120; ++i)
    check(!almost_four_seconds.push(voice, .9f), "3.84s speech retained");
  for (int i = 0; i < kEndSilenceFrames - 1; ++i)
    check(!almost_four_seconds.push(zero, 0.f), "terminal silence excluded from speech span");
  const auto near_limit = almost_four_seconds.push(zero, 0.f);
  check(near_limit && !near_limit->too_long, "preroll plus 3.84s speech plus end wait fits");

  SpeechVad long_voice;
  for (int i = 0; i < 4 * kSampleRate / kFrameSamples - 1; ++i) check(!long_voice.push(voice, .9f), "under 4 seconds");
  const auto truncated = long_voice.push(voice, .9f);
  check(truncated && truncated->too_long && truncated->samples.empty(), "4 seconds drop");
  for (int i = 0; i < 300; ++i) check(!long_voice.push(voice, .9f), "no split commands");
  for (int i = 0; i < kEndSilenceFrames; ++i) check(!long_voice.push(zero, 0.f), "rearm silence");
  for (int i = 0; i < 15; ++i) check(!long_voice.push(voice, .9f), "rearmed onset");
  for (int i = 0; i < kEndSilenceFrames - 1; ++i) check(!long_voice.push(zero, 0.f), "rearmed tail");
  check(long_voice.push(zero, 0.f).has_value(), "recover after overlong utterance");
  vad.discard_until_silence();
  for (int i = 0; i < 80; ++i) check(!vad.push(voice, .9f), "discard audio during inference");
  for (int i = 0; i < kEndSilenceFrames - 1; ++i) check(!vad.push(zero, 0.f), "guard silence");
  check(!vad.push(zero, 0.f), "guard releases without an utterance");

  for (float probability : {-0.1f, 1.1f, std::numeric_limits<float>::infinity(),
                            std::numeric_limits<float>::quiet_NaN()}) {
    bool rejected = false;
    try { SpeechVad invalid; invalid.push(zero, probability); }
    catch (const std::invalid_argument&) { rejected = true; }
    check(rejected, "invalid VAD probability");
  }
  // 큰 비음성도 발화로 만들지 않으며 작은 발화도 음량으로 차단하지 않는다.
  SpeechVad probability_gate;
  for (int i = 0; i < 100; ++i)
    check(!probability_gate.push(voice, .1f), "loud non-speech is not an utterance");
  AudioFrame soft{};
  soft.fill(.0001f);
  const auto background = probability_gate.noise_dbfs();
  for (int i = 0; i < kStartVoiceFrames; ++i)
    check(!probability_gate.push(soft, .9f), "quiet speech does not require noise calibration");
  for (int i = 0; i < kEndSilenceFrames - 1; ++i)
    check(!probability_gate.push(zero, 0.f), "wait before final quiet syllable");
  check(!probability_gate.push(soft, .4f), "lower exit threshold preserves a final syllable");
  for (int i = 0; i < kEndSilenceFrames - 1; ++i)
    check(!probability_gate.push(zero, 0.f), "final syllable restarts end wait");
  const auto quiet_speech = probability_gate.push(zero, 0.f);
  int quiet_preserved = 0;
  if (quiet_speech) for (auto x : quiet_speech->samples) if (x == .0001f) ++quiet_preserved;
  check(quiet_speech && quiet_preserved == (kStartVoiceFrames + 1) * kFrameSamples,
        "quiet onset and final syllable retained");
  check(probability_gate.noise_dbfs() == background, "noise estimate frozen throughout speech");
  SpeechVad background_tracker;
  check(!background_tracker.noise_dbfs(), "startup does not assume a silent calibration");
  for (int i = 0; i < 32; ++i) background_tracker.push(soft, .1f);
  const auto before_noise = background_tracker.noise_dbfs();
  background_tracker.push(voice, .1f);
  check(before_noise && background_tracker.noise_dbfs() &&
        *background_tracker.noise_dbfs() - *before_noise <=
            static_cast<float>(kFrameSamples) / kSampleRate + .0001f,
        "background rise limited to 1 dB per second");
  SpeechVad initial_outlier;
  initial_outlier.push(soft, .1f);
  check(!initial_outlier.noise_dbfs(), "first quiet sample does not fix the noise baseline");
  for (int i = 0; i < 31; ++i) initial_outlier.push(voice, .1f);
  check(initial_outlier.noise_dbfs() && std::abs(*initial_outlier.noise_dbfs() + 20) < .001f,
        "initial background uses a median rather than a startup outlier");
  SpeechVad immediate;
  for (int i = 0; i < kStartVoiceFrames; ++i) immediate.push(soft, .9f);
  for (int i = 0; i < kEndSilenceFrames - 1; ++i) immediate.push(zero, 0.f);
  check(immediate.push(zero, 0.f).has_value() && !immediate.noise_dbfs(),
        "speech from the first frame works before any background statistics");
  for (float sample : {1.1f, -1.1f, std::numeric_limits<float>::infinity(),
                       std::numeric_limits<float>::quiet_NaN()}) {
    auto bad = voice;
    bad[0] = sample;
    bool rejected = false;
    try { silence.push(bad, .9f); } catch (const std::invalid_argument&) { rejected = true; }
    check(rejected, "invalid PCM sample");
  }
  check(!mean_token_score({}), "no text tokens");
  check(mean_token_score({0, 1}).value_or(-1) == 0.5f, "mean diagnostic score");
  for (float bad : {-0.1f, 1.1f, std::numeric_limits<float>::infinity(),
                    std::numeric_limits<float>::quiet_NaN()})
    check(!mean_token_score({0.5f, bad}), "invalid token score");
  check(capture_buffer_age_ns(100, 20, 150) == 30, "capture end age preserves old buffers");
  check(capture_buffer_age_ns(100, 20, 120) == 0, "capture end exactly at clock");
  check(capture_buffer_age_ns(100, 20, 110) == 10, "ahead end uses older start bound");
  check(capture_buffer_age_ns(100, 20, 100) == 0, "capture start at clock");
  check(!capture_buffer_age_ns(101, 20, 100), "future capture start rejected");
  check(!capture_buffer_age_ns(UINT64_MAX, 20, 100), "missing capture timestamp rejected");
  check(!capture_buffer_age_ns(100, 20, UINT64_MAX), "missing clock rejected");
  check(!capture_buffer_age_ns(100, 0, 110), "empty capture duration rejected");
  check(!capture_buffer_age_ns(100, 1000000001ULL, 110), "oversized capture rejected");
  check(capture_buffer_age_ns(0, 10000000, 6000000000ULL) == 5990000000ULL,
        "stale capture retains age beyond five seconds");
  // V3(부스, 기본 꺼짐): 4초 제한에 닿은 구간을 버리지 않고 잘라 넘긴다. 결과를 "프레임:표본수"로
  // 이어 적고, 잘린 구간은 "/gap"·"/max", 앞 절단에서 이어진 구간은 "+"를 붙인다.
  using Probability = std::function<float(int)>;
  const auto run = [](int frames, const Probability& probability, bool split, int discard_at = -1) {
    SpeechVad vad(split);
    AudioFrame frame;
    frame.fill(0.01f);
    std::string out;
    for (int i = 0; i < frames; ++i) {
      if (i == discard_at) vad.discard_until_silence();
      const auto result = vad.push(frame, probability(i));
      if (!result) continue;
      out += std::to_string(i) + ':' + (result->too_long ? "too_long" : std::to_string(result->samples.size())) +
             (result->split == SplitCut::Gap ? "/gap" : result->split == SplitCut::Max ? "/max" : "") +
             (result->continues_split ? "+" : "") + ' ';
    }
    return out;
  };
  const auto expect = [&](const std::string& got, const std::string& want, const char* label) {
    check(got == want, label);
    if (got != want) std::cerr << "  got \"" << got << "\" want \"" << want << "\"\n";
  };
  const Probability unbroken = [](int) { return 0.9f; };
  const Probability long_then_short = [](int i) {
    return i < 312 ? 0.9f : (i < 375 ? 0.05f : (i < 422 ? 0.9f : 0.05f));
  };
  const Probability short_command = [](int i) { return i < 31 ? 0.05f : (i < 78 ? 0.9f : 0.05f); };
  check(!SpeechVad().split_long() && SpeechVad(true).split_long(), "V3 is off by default");
  expect(run(625, unbroken, false), "124:too_long ", "default still drops at 4 s");
  expect(run(625, unbroken, true), "124:64000/max 249:64000/max+ 374:64000/max+ 499:64000/max+ 624:64000/max+ ",
         "V3: 20 s unbroken speech becomes 4 s segments without a drop");
  // 마지막 992 ms 안의 96 ms 이상 틈(110~113) 직전에서 자르고, 틈부터는 다음 구간 앞으로 잇는다.
  const Probability gap_late = [](int i) { return i < 110 ? 0.9f : (i < 114 ? 0.05f : 0.9f); };
  expect(run(300, gap_late, true), "124:56320/gap 234:64000/max+ ", "V3: cut at the last gap, carry the rest");
  // 틈이 마지막 992 ms보다 앞이면 남는 부분이 앞 보존 범위를 넘으므로 4초 지점에서 자른다.
  const Probability gap_early = [](int i) { return i < 40 ? 0.9f : (i < 44 ? 0.05f : 0.9f); };
  expect(run(200, gap_early, true), "124:64000/max ", "V3: a gap older than 992 ms is not a cut point");
  const Probability dip = [](int i) { return i < 110 ? 0.9f : (i < 112 ? 0.05f : 0.9f); };
  expect(run(200, dip, true), "124:64000/max ", "V3: a 64 ms dip is not a gap");
  expect(run(400, short_command, true), run(400, short_command, false), "V3: a short command is unchanged");
  expect(run(470, long_then_short, true), "124:64000/max 249:64000/max+ 328:40448+ 438:48640 ",
         "V3: speech then silence ends the carried segment; a new utterance does not continue");
  expect(run(470, long_then_short, true, 130), "124:64000/max 438:48640 ", "V3: a discard breaks the chain");
  {
    SpeechVad split_vad(true);
    AudioFrame frame{};
    std::optional<VadResult> segment;
    for (int n = 0; n < 300 && !segment; ++n) segment = split_vad.push(frame, gap_late(n));
    check(segment && segment->split == SplitCut::Gap && !segment->too_long && split_vad.active(),
          "V3 gap segment is marked and speech continues");
    check(segment && segment->end_quiet_frames == 15, "V3 utterance end is the last voice before the gap");
  }
  {
    SpeechVad plain;
    for (int i = 0; i < 20; ++i) plain.push(voice, .9f);
    std::optional<VadResult> ended;
    for (int i = 0; i < kEndSilenceFrames && !ended; ++i) ended = plain.push(zero, 0.f);
    check(ended && ended->end_quiet_frames == kEndSilenceFrames && ended->split == SplitCut::None &&
              !ended->continues_split, "ordinary segment keeps the shared end wait");
  }
  // V3 보호 규칙: 잘린 구간의 인덕션 켜기·올리기는 막고, 마지막 토큰이 끝 0.5 s 안이면 모두 막는다.
  {
    const std::vector<std::string> tokens = {"하", "이", "엘", "지", "인", "덕", "션", "꺼", "."};
    const auto at = [](float last) {
      return std::vector<float>{0.1f, 0.2f, 0.3f, 0.4f, 1.0f, 1.1f, 1.2f, last, 3.95f};
    };
    const auto guard = [](const char* reason) { return std::string(reason ? reason : "none"); };
    expect(guard(split_guard("IND_ON", tokens, at(2.0f), 4.0f)), "raise_blocked", "IND_ON blocked");
    expect(guard(split_guard("IND_UP", tokens, at(2.0f), 4.0f)), "raise_blocked", "IND_UP blocked");
    expect(guard(split_guard("IND_ON", tokens, at(3.9f), 4.0f)), "raise_blocked", "raise wins over tail");
    for (const char* intent : {"FAN_OFF", "IND_OFF", "FAN_SET", "IND_DOWN"}) {
      expect(guard(split_guard(intent, tokens, at(3.4f), 4.0f)), "none", "last token 0.6 s before the cut passes");
      expect(guard(split_guard(intent, tokens, at(3.5f), 4.0f)), "tail_cut", "last token 0.5 s before the cut");
      expect(guard(split_guard(intent, tokens, at(3.7f), 4.0f)), "tail_cut", "last token near the cut");
    }
    expect(guard(split_guard("FAN_OFF", tokens, {}, 4.0f)), "tail_cut", "no token times is unverifiable");
    expect(guard(split_guard("FAN_OFF", {".", "\u2581"}, {0.1f, 0.2f}, 4.0f)), "tail_cut",
           "punctuation only is unverifiable");
    for (const char* intent : {"NONE", "DROP"})
      expect(guard(split_guard(intent, tokens, at(3.9f), 4.0f)), "none", "non-executing results are not guarded");
  }
  std::cout << "audio_checks=" << checks << " failures=" << failures << '\n';
  return failures == 0 ? 0 : 1;
}
