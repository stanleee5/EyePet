# 개발 도구

일반 빌드에는 아이콘 생성 도구만 사용. 앱은 `Characters/`의 완성된 이미지를 읽음

| 경로 | 역할 |
|---|---|
| `icons/app_icon.swift` | `Resources/AppIcon.png`로 앱 아이콘 생성. `build.sh`에서 실행 |
| `artwork/prepare.sh` | `slime`, `blue-snail`의 레이어와 미리보기 재생성 |
| `artwork/originals/`, `artwork/generator/` | 위 두 캐릭터의 원화와 생성 코드 |
| `artwork/cutouts/`, `artwork/frames/` | 배경 제거, 크기 조정, 외곽선과 액자 제작 |
| `artwork/eyes/`, `artwork/lids/`, `artwork/specs/` | 눈과 눈꺼풀 제작 도구, 캐릭터별 좌표 |
| `artwork/make_homer.swift` | 호머 원화에서 눈과 표정 추출 |
| `overlays/eye_overlay.c` | 두 이미지에서 바뀐 픽셀만 레이어로 추출 |

개별 도구의 입력과 옵션은 각 파일 상단 참고. 원본을 덮어쓰는 도구가 있으므로 별도 작업 폴더에서 실행할 것

## 캐릭터 재생성

```bash
bash tools/artwork/prepare.sh
```

- 저장소 루트에서 실행. Swift와 libpng 필요
- `Characters/MapleStory/`에 있는 두 캐릭터의 PNG와 `eyes.json`을 덮어씀
- 원화나 생성 코드를 수정하면 결과물도 함께 커밋

## 레이어 추출

```bash
mkdir -p build
cc -O2 tools/overlays/eye_overlay.c $(libpng-config --cflags --ldflags) -o build/eye_overlay
build/eye_overlay idle.png closed.png closed.overlay.png
```

- 정적인 sRGB PNG만 지원. libpng 필요
- 합성 결과를 원본 픽셀과 비교해 검증함
- 바뀐 픽셀이 반투명하거나 투명해지는 경우 레이어 대신 전체 이미지 사용
- 추출 후 기존 `closed.png`는 캐릭터 폴더 밖에 보관. 남겨 두면 레이어보다 우선 적용됨
