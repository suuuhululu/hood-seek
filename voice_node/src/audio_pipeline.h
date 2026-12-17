#pragma once

#include <array>
#include <cstdint>
#include <deque>
#include <optional>
#include <string>
#include <vector>

namespace hoodseek::voice {

constexpr int kSampleRate = 16000;
constexpr int kFrameSamples = 512;  // Silero 16 kHz의 한 입력 조각, 32 ms
constexpr int kStartVoiceFrames = 7;  // 224 ms, 200 ms 이상을 조각 단위로 확인
constexpr int kEndSilenceFrames = 17;  // 544 ms, 종료 대기
constexpr int kPrerollFrames = 31;  // 992 ms, 앞의 짧은 활성어 보존
// V3(부스, 기본 꺼짐) 자르는 틈: 종료 문턱 미만 96 ms.
constexpr int kSplitGapFrames = 3;
// V3 끝 여유: 잘린 구간에서 마지막 토큰이 잘린 끝에서 이보다 가까우면 막는다. SenseVoice 토큰
// 시각은 음절의 시작이라 끝 음절 길이(합성 「꺼」 0.26~0.32 s)가 먼저 들어간다. 0.3 s에서는
// 「후드 꺼 / 지 마세요」 6건 중 2건이 FAN_OFF로 지나갔다(2026-12-01 Mac, say Yuna 합성).
constexpr float kSplitTailS = 0.5f;
using AudioFrame = std::array<float, kFrameSamples>;

// V3에서 4초 제한에 닿아 잘린 구간의 자른 지점. None은 침묵으로 끝난 보통 구간이다.
enum class SplitCut { None, Gap, Max };

struct VadResult {
  std::vector<float> samples;
  bool too_long;
  // 세그먼트를 끝낸 연속 비음성 프레임 수. 발화 끝 시각 계산에 쓴다. V3로 잘린 구간은 잘린 끝 뒤 길이다.
  int end_quiet_frames = kEndSilenceFrames;
  SplitCut split = SplitCut::None;  // 잘렸으면 split_guard()를 거쳐야 한다
  bool continues_split = false;     // V3로 잘린 앞 구간의 남은 부분에서 끊김 없이 시작했는지(E2)
};

float frame_dbfs(const AudioFrame& frame);
std::optional<float> mean_token_score(const std::vector<float>& scores);

// All times use the same pipeline running-time clock. If the buffer end is
// ahead of that clock, its known start is the conservative freshness bound.
std::optional<std::uint64_t> capture_buffer_age_ns(std::uint64_t start_ns,
                                                 std::uint64_t duration_ns,
                                                 std::uint64_t clock_ns);

// V3 보호 규칙. 끝이 잘린 구간의 분류 결과(intent)를 막을 사유를 돌려주고, 막지 않으면 nullptr.
// 인덕션을 켜거나 올리는 명령은 "raise_blocked"(「켜지 마」가 「켜」로 잘린 경우), 나머지 실행
// 명령은 문장부호가 아닌 마지막 토큰 시각이 끝에서 kSplitTailS 안이거나 확인할 수 없으면
// "tail_cut"이다. tokens·times는 SenseVoice 결과의 토큰과 구간 시작 기준 시각(초)이다.
const char* split_guard(const std::string& intent, const std::vector<std::string>& tokens,
                        const std::vector<float>& times, float duration_s);

class SpeechVad {
 public:
  // split_long(V3, 기본 꺼짐): 4초 제한에 닿은 구간을 버리지 않고 마지막 992 ms 안의 틈 직전
  // 음성 끝(틈이 없으면 그 지점)에서 잘라 내보내고, 남은 부분은 다음 구간의 앞으로 잇는다.
  explicit SpeechVad(bool split_long = false) : split_long_(split_long) {}
  std::optional<VadResult> push(const AudioFrame& frame, float speech_probability);
  void discard_until_silence();
  std::optional<float> noise_dbfs() const { return noise_dbfs_; }
  bool active() const { return active_; }  // 발화 구간 안인지(Silero 상태 갇힘 감시용)
  bool split_long() const { return split_long_; }

 private:
  std::optional<float> noise_dbfs_;
  std::deque<float> noise_history_;
  int voiced_ = 0;
  int quiet_ = 0;
  int utterance_samples_ = 0;
  bool active_ = false;
  bool discarding_ = false;
  std::deque<AudioFrame> history_;
  std::vector<float> samples_;
  bool split_long_ = false;
  std::size_t gap_voice_end_ = 0;  // V3: 마지막 틈 앞 마지막 음성의 끝(samples_ 위치). 0이면 틈 없음
  bool continuing_ = false;        // 지금 모으는 구간이 V3 절단의 남은 부분에서 시작했는지
};

}  // namespace hoodseek::voice
