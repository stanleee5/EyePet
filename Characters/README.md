# 캐릭터 규격

## 추가 방법

1. 아래 폴더에 캐릭터 폴더를 만들고 `idle` 이미지 추가
2. 설정의 캐릭터 탭에서 **새로고침** 후 선택

```text
~/Library/Application Support/EyePet/Characters/
└── MyGroup/            # 그룹, 생략 가능
    └── my-pet/         # 캐릭터 이름
        ├── idle.png    # 필수
        └── closed.png
```

- 캐릭터 폴더 이름은 그룹과 관계없이 고유해야 함
- 기본 캐릭터와 이름이 같으면 사용자 캐릭터가 우선. 그룹을 생략하면 기존 그룹 유지
- 앱을 교체해도 사용자 폴더는 유지됨
- 목록은 그룹 이름, 캐릭터 이름순. 그룹이 없는 캐릭터는 마지막에 표시

## 이미지

| 파일 이름 | 표시 시점 |
|---|---|
| `idle` | 평소, 필수 |
| `alert` | 알람 |
| `exercise` | 운동 중 |
| `closed` | 눈 감기 |
| `done` | 완료 확인 및 축하 |
| `preview.png` | 본 이미지를 불러오는 동안 표시. 긴 변 224px 권장 |

- PNG, GIF, JPG, JPEG, HEIC, WebP 지원. 배경이 투명한 PNG나 GIF 권장
- 없는 이미지는 `idle`로 대체

## 레이어

`idle`에서 바뀐 부분만 그린 투명 PNG를 겹쳐 표정 표현 가능

- `closed.overlay.png`는 깜빡임과 눈 감기, `done.overlay.png`는 완료 표정에 사용
- 캔버스 크기는 `idle`과 같아야 함
- 같은 상태의 전체 이미지가 있으면 전체 이미지가 우선
- 레이어 추출은 [eye_overlay](../tools/README.md#레이어-추출) 사용

## 움직이는 눈

`eyes.json`을 추가하면 눈동자가 커서나 운동 방향을 따라 움직임. 예시는 [pepe](Meme/pepe/eyes.json), [slime](MapleStory/slime/eyes.json), [blue-snail](MapleStory/blue-snail/eyes.json) 참고

`base`, `mask`, `eyes`, `pupilRadius`, `pupilColor`는 필수, 나머지는 선택

| 항목 | 역할 |
|---|---|
| `base` | 원래 눈동자를 지운 이미지. `eyes_base.overlay.png` 같은 레이어도 가능 |
| `mask` | 눈동자를 그릴 영역만 불투명한 이미지 |
| `eyes` | 눈동자 위치(`x`, `y`)와 이동 범위(`rangeX`, `rangeY`). `image`로 눈동자 이미지 지정 가능 |
| `pupilRadius`, `pupilColor` | 눈동자 반지름과 색 |
| `blink` | 눈 감기 자세와 다른 깜빡임 이미지 |
| `tintSockets` | 눈 색 변경 시 눈동자 그림을 유지하고 마스크 안의 배경에 색 적용 |
| `motion.cursorCenterY` | 커서 추적 기준 높이. 펫 기본 높이 104 기준 |
| `motion.stretch` | 몸 늘어남 |
| `motion.steadyDuringExercise` | 운동 중 몸 고정 |
| `motion.restTransition` | 눈 감기 자세 전환 효과 |
