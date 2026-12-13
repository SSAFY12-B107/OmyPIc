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

## 9단계 · 공개 문제 음성

API와 Worker 실행에 AWS 키, S3 버킷, AWS SDK가 필요하지 않다. DB 연결은 여전히 필요하다. 기존 API의 `audio_s3_url` 필드명은 호환을 위해 유지하며 값은 브라우저가 재생할 URL이다. 신규 데이터는 `audio_url`을 우선한다. 프론트는 URL의 리전을 바꾸지 않는다.

공개 가능한 영어 문제 한 개를 UTF-8 텍스트 파일 하나로 준비한다. 기존과 같이 gTTS에 본문을 보내므로 사용자 녹음, 개인정보, 비공개 문제는 넣지 않는다. 저장소 루트에서 다음 명령으로 정적 파일을 만든다.

```bash
python Backend/scripts/generate_problem_audio.py --output Frontend/public/problem-audio prompts/*.txt
```

출력된 파일별 `/problem-audio/<hash>.mp3`를 문제 자료의 audio_url 열에 기록한다. 배포 대상 웹 빌드에 해당 파일을 포함해야 한다. 생성만으로 CI에 전송되지 않는다. Vite가 public 파일을 복사하고 OCI의 웹 컨테이너에서 Caddy가 제공한다. 기존 MP3를 사용할 권한이 있다면 같은 폴더에 별도 파일명으로 배치하고 해당 상대 경로를 사용해도 된다.

기존 저장 데이터의 외부 URL은 그대로 유지된다. 전환 전 재생 가능한 파일과 새 URL을 대조하고 이전 웹 버전에 필요한 파일도 보존한다. 기존 버킷과 DB를 이 스크립트에서 읽거나 삭제하지 않는다.
