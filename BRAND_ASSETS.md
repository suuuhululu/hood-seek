# LG 브랜드 자산(글꼴·로고) 사용 고지

HOOD&SEEK(제24회 임베디드SW경진대회 스마트 가전 부문, Team Ro92n)에서 쓴 LG전자 글꼴·로고·배경 이미지의 출처와 사용 조건, 이 저장소에서 지키는 원칙을 정리한 문서입니다. 외부 구성 요소 전체는 [THIRD_PARTY.md](THIRD_PARTY.md)에 있습니다.

- 글꼴과 배경 이미지는 **저작권**, 로고와 「ThinQ」 표기는 **상표권**의 대상입니다. 그래서 이 문서는 「저작권 허락」이 아니라 「브랜드 자산 사용 고지」입니다.
- 이 자산에는 저장소의 [MIT 라이선스](LICENSE)가 적용되지 않습니다.
- 표기: **[실측]** 직접 확인(방법·날짜), **[문서]** 저장소 문서·코드 인용, **[추정]** 아직 확인하지 못한 해석(확인 방법과 함께). 확인하지 못한 것은 6절에 모았습니다.

## 1. 사용한 자산

| 자산 | 기기에 둔 파일 | 받은 곳 |
|---|---|---|
| LG EI Text 글꼴 (Light·Regular·SemiBold·Bold) | `LGEITextTTF-{Light,Regular,SemiBold,Bold}.ttf` | [LG전자 브랜드 Asset](https://www.lge.co.kr/company/info/brandAsset)의 `LG-EI-text-ttf.zip` |
| LG EI Headline 글꼴 (Thin·Light·Regular·Semibold) | `LGEIHeadlineTTF-{Thin,Light,Regular,Semibold}.ttf` | 같은 페이지의 `LG-EI-Headline-ttf.zip` |
| LG전자 로고 | `lge_logo_kr_heritagered_grey_rgb.png` (3211×1127) | 같은 페이지의 한국어 로고 묶음 |
| LG 그라디언트 배경 | `LG_Electronics_Gradient_02_RGB.jpg` | 같은 페이지의 그라디언트 2 |

- [문서] 기기 파일 이름은 [`flutter_app/README.md`](flutter_app/README.md) 「FONT_DIR에 둘 파일」과 `flutter_app/lib/brand_fonts.dart`에 있습니다. 로고를 브랜드 Asset 페이지에서 받는다는 것은 [UI 설계 v1](docs/2026-10-24-flutter-ui-design-v1.md) §1 「로고·워드마크」(PM 확인 10/24), 글꼴 원본 압축 파일 이름은 `docs/ui-mockup/v1/fonts/README.txt`에 있습니다.
- [실측 2026-11-30, 페이지 열람] 위 네 파일 이름(`LG-EI-text-ttf.zip`, `LG-EI-Headline-ttf.zip`, `lge_logo_kr_heritagered_grey_rgb.png`, `LG_Electronics_Gradient_02_RGB.jpg`)이 브랜드 Asset 페이지의 내려받기 목록에 그대로 있습니다.
- [실측 2026-11-30, [비주얼 아이덴티티](https://www.lge.co.kr/company/info/visualIdentity) 열람] LG EI Text는 LG Smart UI 서체의 이름이 바뀐 것이고, LG EI Headline은 LG Smart 서체의 조형 요소를 계승해 만든 서체입니다.
- [실측 2026-11-30, 팀원 Mac에 설치된 `LGEITextTTF-Regular.ttf` · `LGEIHeadlineTTF-Regular.ttf`의 name 표를 fontTools 4.63.0으로 읽음] 글꼴 파일 안에는 저작권 문구만 있고 라이선스 문구(nameID 13)는 없습니다. 임베딩 플래그는 둘 다 `fsType=8`(편집 가능 임베딩 허용)입니다.
  - Text: `Copyright © 2018 by LG. All rights reserved.`
  - Headline: `Copyright © LG Electronics Inc. All rights reserved. Font Designed by Sandoll Inc.`
- [실측 2026-11-30 PM PC, `unzip -l`] `LG-EI-text-ttf.zip`은 TTF 4개(파일 날짜 2023-06-21), `LG-EI-Headline-ttf.zip`은 TTF 5개와 `LGEIHeadlineVF.ttf`(2023-09-19)이고, 로고 · 그라디언트 묶음(`lge_logo_kr_heritagered_grey_all.zip` · `LG_Electronics_Gradient_all.zip`)까지 네 묶음 모두 라이선스 · README 파일이 없다. 네 묶음은 2026-10-27 20:20–20:21에 저장됐고 파일 이름이 브랜드 Asset 페이지 내려받기 목록과 같다. 받은 주소는 파일에 남아 있지 않다.

## 2. 저장소에서 보이는 곳

| 곳 | 무엇이 보이나 | 원본 파일이 들어 있나 | 결정 |
|---|---|---|---|
| Pi 5 앱(심사 화면) | 글꼴: 화면 전체. 로고: 상단 바·시작 화면. 그라디언트: 시작 화면 배경 | 없음. 기기 폴더(`FONT_DIR`)에서 실행 중에 읽고, 없으면 Noto Sans KR·로고 없음·기본 배경으로 그림 | D-047 |
| README 데모 GIF 2개 (`docs/assets/03-fire-lock.gif`, `05-pet-lock.gif`) | 화면 녹화에 찍힌 앱 상단 바 로고와 모니터 속 로고. 앱 글자는 기기에서 LG EI로 그린 것 | 없음(픽셀로만 보임) | D-068 |
| 결선 발표 자료 (`docs/assets/2026-11-06-final-presentation.pdf`) | LG전자 로고, ThinQ 표기 | **LG 글꼴 서브셋 8개(쓴 글자만)가 박혀 있음.** 글꼴 파일과 Keynote 원본은 없음 | D-070 |
| 결선 대본 (`docs/2026-11-06-final-script.md`) | ThinQ 표기(글자) | 없음 | D-070 |
| 12/11 VIP 시연 대본 (`docs/2026-12-11-vip-demo-script.md`, #295) | ThinQ 표기(글자, 「상용화되면 ThinQ 앱과 연동」) | 없음 | D-070 (PM 결정 2026-12-15 — 결선 대본과 같은 범위) |
| 홍보 영상 (`docs/assets/2026-11-23-promo-main.mp4` · `2026-11-23-promo-short.mp4`, 미리보기 `06-promo.gif`. #238에서 추가) | 화면 오른쪽 위와 앱 상단 바의 LG전자 로고, LG EI 글꼴로 쓴 글자 | 없음(글꼴 데이터 없음) | D-071 |
| 부스 리플렛 (`docs/assets/2026-12-09-booth-leaflet.pdf`, 12/9 ~ 12/11 전시 배포본의 인쇄 파일. 목업 `2026-12-09-booth-leaflet-{inside,outside}.jpg`) | LG EI Text · LG EI Headline으로 쓴 글자. LG전자 로고 · ThinQ 표기는 없음 | 없음. 글자를 모두 윤곽선으로 바꿈(PDF 안 글꼴 0개) | D-071 (PM 결정 2026-12-14 — 대회 수상팀 전시 배포물, 비상업) |
| UI 목업 (`docs/ui-mockup/v1/*.html`) | 글꼴 이름만 참조. `fonts/`·`images/`에는 README만 있어 Noto Sans KR로 대체됨 | 없음 | UI 설계 v1 §2.3 |

- [문서] 결정 번호는 [결정 대장](docs/ai-integration-decisions.md)의 항목입니다.
- [실측 2026-11-30] `git ls-files | grep -iE 'LGEI|LG-EI|lge_logo|Gradient_0|\.key$'` → 0줄. 저장소가 추적하는 글꼴 파일은 Noto Sans KR 3개(`flutter_app/assets/fonts/`, SIL OFL 1.1)뿐입니다.

## 3. LG전자가 공개한 사용 조건

[실측 2026-11-30, 아래 다섯 페이지 열람]

| 페이지 | 확인한 내용 |
|---|---|
| [브랜드 Asset](https://www.lge.co.kr/company/info/brandAsset) (lge.co.kr) | 로고·글꼴·그라디언트 내려받기를 제공합니다. 자산별 사용 조건 문구는 없습니다. 바닥글: 「본 사이트의 모든 콘텐츠는 저작권법의 보호를 받는 바, 무단 전재, 복사, 배포 등을 금합니다.」 |
| [CI](https://www.lge.co.kr/company/info/ci) (lge.co.kr) | 「로고 사용 시 절대로 비례나 간격, 크기를 임의로 변경할 수 없으며 (규정된 파일 사용) 색상 역시 색상 규정을 준수해야 합니다.」 규정 색은 LG RED(`#A50034`)·LG GRAY·WHITE 세 가지입니다. |
| [Typography](https://www.lg.com/global/our-identity/typography/) (lg.com/global) | LG EI Headline·LG EI Text를 OTF·TTF 묶음으로 제공합니다. 페이지에 라이선스 문구는 없습니다. |
| [Logo](https://www.lg.com/global/our-identity/logo/) (lg.com/global) | 로고 둘레 여백과 간격 비율, 색 변형, 다른 로고와 나란히 쓸 때의 LG Partnership Template을 안내합니다. 사용 조건 문구는 없습니다. |
| [Legal Statement](https://www.lg.com/global/legal/) (lg.com/global) | 사이트 자료는 개인적·비상업적 용도로 한 부 내려받거나 인쇄할 수 있고, 자료를 고치거나 저작권·상표 표시를 지우지 않아야 합니다. 상업적 용도의 복제·배포·전송은 LG전자의 서면 동의가 필요하고, 내려받은 자료의 소유권과 지식재산권은 LG전자에 있습니다. |

- 글꼴·로고 전용 라이선스 문구는 어느 페이지에도 없고, 사이트 일반 조항만 있습니다. Legal Statement는 lg.com/global 사이트 전체에 대한 조항이며, 이 프로젝트의 파일은 lge.co.kr에서 받았습니다.
- 그래서 공개 조항만으로 판단하지 않고, 4절의 LG전자 답변과 5절의 원칙을 함께 적습니다.

## 4. LG전자 고객상담 답변

- [실측 2026-12-01, 이수현이 lge.co.kr 1:1 문의 내역 확인] 이수현이 2026-10-27(화) 11:30 LG전자 웹페이지 1:1 문의(접수번호는 이수현 보관)로, 브랜드 Asset 페이지의 LG EI Headline · LG EI Text를 개발완료보고서와 발표용 PPT에 써도 되는지(PPT 제작 · 현장 발표, 글꼴이 든 PDF로 심사용 제출)와 출처 표기 등 지킬 조건이 있는지 물었습니다. 같은 날 13:58에 답변을 받았습니다.
- 답변 결론: 브랜드 Asset 페이지에 공개된 로고 · 폰트 등 내려받을 수 있는 자료는 상업적 이용도 가능한 공개 자료이고, 그래서 PPT 제작과 공개 현장 발표에 쓰는 것도 가능합니다. 지킬 조건은 따로 안내되지 않았습니다. 답변 원문은 옮기지 않습니다.
- 이 답변은 3절의 사이트 일반 조항(개인적 · 비상업적 용도)보다 브랜드 Asset 페이지 자료에 대해 구체적이므로, 1절의 네 파일에는 이 답변을 따릅니다.
- 범위 해석([결정 대장](docs/ai-integration-decisions.md) D-071): 질문은 글꼴 · 발표 자료였지만 답변이 로고를 포함한 Asset 페이지 자료 전체를 열어 두었으므로, 2절의 로고 · 글꼴 사용처(앱 화면, 데모 GIF, 발표 자료, 홍보 영상과 그 YouTube 게시, 공개 저장소)가 모두 이 범위에 든다고 봅니다. ThinQ 표기는 Asset 페이지 자료가 아니고 문의하지도 않았습니다.

## 5. 이 저장소에서 지키는 원칙

1. **원본 파일은 저장소에 넣지 않습니다.** 글꼴·로고·배경 파일은 기기 폴더에만 두고 앱이 실행 중에 읽습니다(D-047 · D-063, `FONT_DIR`). 필요한 사람은 위 공식 페이지에서 직접 받습니다.
2. **LG전자가 공식 배포한 파일만 씁니다.** 검색으로 구한 사본은 쓰지 않습니다(UI 설계 v1 §1).
3. **로고의 비율과 색을 바꾸지 않습니다.** 화면 크기에 맞춰 비율을 유지한 채 줄이기만 하고(`flutter_app/lib/widgets/hs.dart`의 `LgLogo`), 경고 창·모달에는 넣지 않습니다(UI 설계 v1 §1).
4. **「ThinQ」 워드마크는 앱 화면에 쓰지 않습니다.** 이 앱은 실제 ThinQ 서비스가 아닙니다. 결선 발표 자료 · 대본과 12/11 VIP 시연 대본만 예외입니다(D-047 · D-070).
5. **예외는 결정 대장에 남긴 세 가지입니다.** 화면 녹화 GIF에 보이는 로고(D-068), 발표 자료 PDF의 로고·ThinQ 표기와 글꼴 서브셋, 결선 · VIP 시연 대본의 ThinQ 표기(D-070), 홍보 영상의 로고와 LG EI 글꼴로 쓴 글자, 부스 리플렛의 LG EI 글꼴로 쓴 글자(윤곽선)(D-071).
6. **LG전자가 답변을 거두거나 범위를 좁히면 바꿉니다.** GIF는 로고를 지운 판으로, 발표 자료는 로고·ThinQ를 가린 판이나 글자를 윤곽선으로 바꾼 판(글꼴 0개)으로 교체하고, 홍보 영상은 내리고 로고와 글꼴을 바꾼 판으로 교체하며, 부스 리플렛은 저장소에서 내립니다(D-068 · D-070 · D-071).
7. 대회 출품작의 시연·발표·기록 같은 **비상업적 용도로만** 씁니다(팀 원칙, PM 결정 2026-12-01, D-071). LG전자 답변은 상업적 이용도 허용하지만, 그 답변은 PPT·발표 문의에 대한 것이라 넓게 쓰지 않습니다. YouTube에 올린 홍보 영상 두 편은 수익 창출을 켜지 않습니다.

## 6. 미확인 사항

| 항목 | 확인 방법 | 담당 |
|---|---|---|
| 받은 주소(URL) — 파일에 기록 없음 | PM 브라우저 다운로드 기록 확인 | PM |
| lge.co.kr 이용약관의 자료 이용 조항 | 브랜드 Asset 페이지 바닥글의 「이용약관」 링크 열람 | 이수현 |
| 「LG」 이름·로고 상표의 등록권리자(7절 [추정]) | [KIPRIS](https://www.kipris.or.kr) 상표 검색에서 「LG」 등록권리자 조회. 기록용 확인. 고지문(7절)·README·D-068은 권리자 이름 없이 「각 권리자의 상표」로 쓰므로(PM 결정 2026-12-01) 결과에 따라 표기를 바꾸지 않음 | 이수현 |

## 7. 상표 및 저작권 고지

LG, LG 로고, ThinQ는 각 권리자의 상표입니다. LG EI Headline·LG EI Text 글꼴과 LG 그라디언트 이미지는 LG전자가 배포한 저작물입니다(Copyright © LG Electronics. All Rights Reserved.). HOOD&SEEK은 Team Ro92n의 대회 출품작이며 LG전자의 제품이나 공식 서비스가 아닙니다.

- [실측 2026-11-30, 페이지 열람] LG 공식 페이지(lg.com/global·us의 법적 고지, lge.co.kr CI·브랜드 Asset, lg.co.kr CI)는 「LG」 이름과 로고의 상표권자를 밝히지 않습니다. [뉴질랜드 법적 고지](https://www.lg.com/nz/legal/)만 「LG Life's Good」이 LG Corp.의 등록 상표라고 적고 있습니다.
- [추정 — 확인: KIPRIS에서 「LG」 상표의 등록권리자 조회] 「LG」 이름과 로고의 상표권은 지주회사 ㈜LG(LG Corp.)가 갖고, LG전자는 사용 계약에 따라 쓰는 것으로 보입니다. 근거는 두 가지입니다. ㈜LG가 LG전자 등 계열사와 「LG 상표 사용」 계약을 맺고 사용료를 받는다는 공시 인용 보도가 있고, 미국 상표 정보 사이트 목록에 「LG」 결합 상표의 권리자가 LG Corp.로 나옵니다(등록 3250589).
- [추정 — 확인: 미국 특허상표청 상표 검색에서 THINQ 권리자 조회] ThinQ는 미국 상표 정보 사이트 목록에 LG Electronics Inc.가 권리자로 나옵니다(등록 7895878 등).

## 8. 다시 확인하는 방법

```bash
# 원본 파일이 저장소에 없는지 (출력 0줄)
git ls-files | grep -iE 'LGEI|LG-EI|lge_logo|Gradient_0|\.key$'
# 추적되는 글꼴 파일 (Noto Sans KR 3개만)
git ls-files | grep -iE '\.(ttf|otf|woff2?)$'
# 발표 자료 PDF에 박힌 글꼴 (D-070: LGEITextTTF·LGEIHeadlineTTF 서브셋 8개 + ArialMT 1개)
pdffonts docs/assets/2026-11-06-final-presentation.pdf
# 기기에 LG 파일이 다 있는지 (「LG files ok」)
PI5=<Pi 5 주소> FONT_DIR=<기기 폴더> flutter_app/tool/check_brand_fonts.sh
```

1절의 비주얼 아이덴티티 페이지와 3절 다섯 페이지는 링크를 열어 다시 확인합니다. 조항이 바뀌면 3절과 아래 날짜를 함께 고칩니다.

*마지막 확인일: 2026-12-01 (3절 페이지 2026-11-30 열람, 4절 문의 내역 2026-12-01 확인)*
