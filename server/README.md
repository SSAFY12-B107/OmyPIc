# OmyPIC 서버 빌드 및 검증 가이드

이 문서는 GitHub Actions에서 컨테이너 이미지를 만들고 검증하는 방법을 설명한다. 이미지 게시 이후의 운영 전환은 별도 단계다.

## 1–6단계 변경 이력

| 단계 | 구현 내용 | 확인 위치 |
|---|---|---|
| 1. CI | GitHub Actions에서 프론트와 백엔드를 독립 검증 | [워크플로](../.github/workflows/ci.yml) |
| 2. 테스트 | ESLint, TypeScript, Vite 빌드와 pytest 실행 | [실행 목록](https://github.com/SSAFY12-B107/OmyPIc/actions/workflows/ci.yml) |
| 3. 이미지 최적화 | Node 빌드와 Caddy 실행을 분리하고 Python 런타임에서 테스트 및 설치 도구 제외 | [웹](../Frontend/Dockerfile) · [API](../Backend/Dockerfile) |
| 4. GHCR | 커밋 전체 SHA로 게시 후 다시 내려받아 이미지 ID 대조 | [게시 스크립트](../.github/scripts/publish-images.sh) |
| 5. ARM64 | 네이티브 러너에서 빌드하고 MP3 변환, 프록시, 정적 자산과 SPA 캐시 검증 | [기동 검사](../.github/scripts/smoke-images.sh) |
| 6. 보안 | Python과 JavaScript/TypeScript에 CodeQL 적용, 두 이미지에 Trivy 적용 | [이미지 검사](../.github/scripts/scan-images.sh) |

## 결과 확인

1. master 대상 PR에서 CI를 확인한다. PR과 수동 실행에서는 이미지를 게시하지 않는다.
2. 코드 분석, 테스트, 이미지 기동 및 취약점 검사 결과를 함께 확인한다. 기동 검사는 외부 서비스 연동이나 전체 사용자 시나리오를 검증하지 않는다.
3. master와 CI 작업 브랜치의 push에서는 모든 필수 검사가 성공한 후에만 검사한 이미지 쌍을 GHCR에 게시한다. 게시 전에 재빌드하지 않는다.
4. publish 실행 요약에서 같은 커밋의 두 digest를 확인한다. 하나라도 검증이 실패하면 해당 이미지 조합을 사용하지 않는다.

## 보안 판정

CodeQL 보안 점수가 7.0 이상이거나 Trivy에서 수정 버전이 표시되는 High 또는 Critical 항목이 있으면 게시가 차단된다. 분석 실패도 차단 사유다. 스캔 상세 결과는 Actions의 trivy-reports 아티팩트에서 7일간 확인할 수 있다.

[최초 검사](https://github.com/SSAFY12-B107/OmyPIc/actions/runs/49083355981) 이후 패키지 업데이트와 런타임 최소화를 적용했다. [재검증 실행](https://github.com/SSAFY12-B107/OmyPIc/actions/runs/49085291425)에서 두 이미지 모두 Critical 및 수정 버전이 표시된 항목이 없었다. 패치가 없는 항목도 보고서에 포함되므로 새 릴리스마다 다시 검토한다.

## 7-1 사전 점검 범위

실행 환경의 자원, 애플리케이션 응답, 데이터 보존 및 전환 전제 조건을 검토한다. 환경별 점검 결과와 작업 절차는 공개 문서에서 분리해 관리한다. 이 단계에서는 Kubernetes 설치와 트래픽 전환을 수행하지 않는다.

## 9단계 · 문제 음성

기존 S3 음원은 남아 있지 않아 이전 대상이 없다. 기존 URL도 재생 가능한 음원 목록으로 사용하지 않는다. 스테이징은 Cloudflare R2 비공개 버킷을 사용한다. AWS 계정과 키는 필요 없다. API는 S3 호환 서명용으로 botocore를 사용한다. DB 연결은 여전히 필요하다.

### MP3 생성

공개 가능한 영어 문제만 UTF-8 텍스트 파일로 준비한다. gTTS에 본문을 전송하므로 사용자 녹음이나 비공개 자료는 제외한다. 저장소 루트에서 다음과 같이 실행한다.

```bash
python Backend/scripts/generate_problem_audio.py --output ../omypic-audio prompts/*.txt
```

생성 도구는 원문 파일명과 로컬 MP3 경로를 출력한다. 웹 이미지에 음원을 포함하거나 저장소로 전송하지 않는다. 파일명은 본문의 SHA-256 해시로 생성한다.

### R2 문제 음원 재생

1. 스테이징 업로드 도구가 반환하는 `problem-audio/<MP3 바이트의 SHA-256>.mp3`를 문제의 `audio_key`에 넣는다. 생성 도구의 로컬 파일명은 본문 해시여서 객체 키와 다를 수 있다. 서명 URL은 저장하지 않는다.
2. API에만 R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET을 주입한다. 운영에서는 전용 읽기 권한을 사용한다. 키 갱신 후 API를 재시작한다.
3. 인증된 시험 생성 응답에서 단일 문제 및 각 모의고사 문제의 `audio_s3_url`에 GET 전용 URL을 발급한다. R2_URL_TTL_SECONDS의 기본값은 3600초다. 만료 후에는 재발급이 필요하며 현재 자동 갱신은 지원하지 않는다. URL 전체를 로그나 영구 저장소에 남기지 않는다.
4. 입력은 audio_key, audio_url, audio_s3_url 순서로 선택한다. 기존 상대 경로와 HTTPS 미디어 주소를 지원한다. 폐기한 AWS 주소와 기존 R2 서명 주소는 재사용하지 않는다. R2 서명은 문제 MP3 경로로 제한한다.

DB 보류 중인 웹 전용 스테이징은 API를 배포하지 않는다. DB 준비 후 신규 API와 웹 이미지를 사용해 인증, 실제 브라우저 재생, 구간 요청, 만료 동작을 확인한다.
