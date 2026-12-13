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

기존 S3 음원은 남아 있지 않아 이전 대상이 없다. 기존 URL도 재생 가능한 음원 목록으로 사용하지 않는다. 새 저장소는 선정 전이다. API와 Worker에서 AWS 필수 설정과 SDK를 제거했으며 DB 연결은 여전히 필요하다.

### MP3 생성

공개 가능한 영어 문제만 UTF-8 텍스트 파일로 준비한다. gTTS에 본문을 전송하므로 사용자 녹음이나 비공개 자료는 제외한다. 저장소 루트에서 다음과 같이 실행한다.

```bash
python Backend/scripts/generate_problem_audio.py --output ../omypic-audio prompts/*.txt
```

생성 도구는 원문 파일명과 로컬 MP3 경로를 출력한다. 웹 이미지에 음원을 포함하거나 저장소로 전송하지 않는다. 파일명은 본문의 SHA-256 해시로 생성한다.

### 저장소 연결 예정

저장소 선정 후 문제별 음원을 새로 생성하고 업로드한다. 업로드한 객체와 문제의 대응 관계를 기록하고 실제 재생 URL을 검증한다. 로컬 경로는 재생 URL로 쓰지 않는다. 문제 자료에서 `audio_url`을 우선하고 API 응답의 `audio_s3_url`은 기존 프론트엔드와의 호환을 위해 유지한다.
