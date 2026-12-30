# EyePet 👀

화면 구석의 펫이 정해진 시간마다 눈 운동을 알려주는 macOS 앱

## 주요 기능

- **알람:** 기본 1시간 간격, 1분~12시간으로 조절 가능. 미루기 지원
- **눈 운동:** 좌우, 위아래, 눈 굴리기, 먼 곳 보기, 눈 감기를 약 40초간 안내. 순서와 시간 변경 가능
- **캐릭터:** 그룹별 캐릭터 제공. 크기와 눈 색 변경, 자동 셔플, 직접 만든 캐릭터 추가 가능
- **조작:** 펫을 드래그해 이동, 우클릭하거나 메뉴 막대의 👀를 눌러 메뉴 열기

숨긴 펫은 메뉴의 **펫 보이기** 또는 앱 재실행으로 다시 표시 가능

## 빌드와 실행

macOS 13 이상, Swift 5.9 이상, Xcode Command Line Tools 필요

```bash
./build.sh
open build/EyePet.app
```

## 구조

| 경로 | 역할 |
|---|---|
| `Sources/EyePet/App/` | 앱 수명 주기, 메뉴 막대, 창 배치 |
| `Sources/EyePet/Exercise/` | 알람, 운동 순서와 진행, 완료 기록 |
| `Sources/EyePet/Characters/` | 캐릭터 검색, 이미지 로딩과 캐시, 셔플 |
| `Sources/EyePet/Rendering/` | 펫과 눈동자 그리기 |
| `Sources/EyePet/Views/` | 펫 조작, 말풍선, 운동 안내 |
| `Sources/EyePet/Settings/` | 설정 화면 |
| `Tests/` | 회귀 테스트 |
| [`Characters/`](Characters/README.md) | 기본 캐릭터와 캐릭터 제작 규격 |
| [`tools/`](tools/README.md) | 아이콘과 캐릭터 이미지 제작 도구 |

## 개발 규약

- 클론 후 `git config --local core.hooksPath .githooks`를 한 번 실행해 Git 훅 활성화
- 테스트는 `./test.sh`로 실행. Swift 6 이상 필요
- 커밋 제목은 `type(scope): description` 형식. 훅에서 형식과 Swift 구문 검사
- 캐릭터 작업 시 `./build.sh --development` 사용. 프로젝트의 `Characters/`를 직접 읽으므로 설정의 **새로고침**으로 반영 가능
- 커밋, 검증, 코드, 문서 작성 기준은 [AGENTS.md](AGENTS.md) 참고
