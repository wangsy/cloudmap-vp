# 클라우드 지도 (Apple Vision Pro)

클라우드의 자원, 비용, 보안을 입체 지도로 눈앞의 방에 놓고 손으로 돌려 보는 visionOS 앱입니다.
Swift, SwiftUI, RealityKit 으로 만들었고 네트워크를 쓰지 않습니다.

*A native visionOS app that places your cloud (AWS, OCI, Google Cloud, Azure) in your room as a 3D map you can grab and turn. Ships with made-up sample data.*

![AWS 샘플](docs/aws.jpg)

| 비용 | 보안 |
|---|---|
| ![Google Cloud 비용](docs/gcp-cost.jpg) | ![Azure 보안](docs/azure-security.jpg) |

**들어 있는 자료는 모두 지어낸 샘플입니다.** 회사 이름, 자원, 금액, 지표, 보안 지적이 실제와 관계없습니다. 클라우드마다 자원 130~150개와 연결 100개 남짓이 있습니다.

## 손짓

| 하고 싶은 것 | 하는 법 |
|---|---|
| 돌리기, 기울이기 | 지도나 그 둘레를 보고 한 손으로 집어 끕니다. 좌우는 끝없이, 위아래는 밑면까지 돕니다 |
| 키우기, 줄이기 | 두 손으로 집어 벌리거나 모읍니다 |
| 옮기기 | 머리글 밑의 흰 막대를 집어 끕니다 |
| 자원 보기 | 자원을 보고 짧게 집습니다. 요약, 비용, 지표, 보안, 연결이 옆에 뜹니다 |
| 클라우드와 보기 바꾸기 | 머리글에서 AWS, OCI, Google Cloud, Azure 와 Infrastructure, Cost, Security 를 고릅니다 |
| 처음 자리 | 머리글의 되돌림 단추 |

## 만들기

Xcode 26 이상(visionOS 26 SDK)과 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 이 있어야 합니다.

```sh
brew install xcodegen
cp Config/Local.xcconfig.example Config/Local.xcconfig   # 팀 ID 와 번들 앞머리를 적습니다
sh scripts/device.sh      # 서명해서 만들고, 짝지은 Vision Pro 에 깔고, 켭니다
```

시뮬레이터에서 보려면 `xcodegen generate` 를 하고 `CloudMapVP.xcodeproj` 를 Xcode 로 엽니다.

아래 둘은 이름이 `cloudcraft-vp` 인 Vision Pro 시뮬레이터를 씁니다. 하나씩 돌립니다.

```sh
sh scripts/test.sh
sh scripts/shots.sh "wait:3;cloud:gcp;lens:cost;wait:2;shot:cost"   # 대본대로 하며 build/shots 에 그림을 찍습니다
```

## 자료

- 샘플은 `samples/clouds.ts` 에 적혀 있습니다. 고친 뒤 `node samples/make.ts`(Node 23.6 이상)를 돌리면 배치와 연결선까지 셈해 `samples/sample-*.json` 을 다시 씁니다.
- 같은 꼴의 파일을 `data/scene.json` 에 두고 만들면 메뉴에 "내 OCI" 가 하나 더 생깁니다. `data/` 와 `build/` 는 git 에 들어가지 않습니다. 실제 자료를 넣어 만든 앱은 남에게 주지 마세요.

## 짜임

- `Core/` 화면 없이 셈하는 것: 자료(`Scene`), 색(`Tone`), 무늬 한 장(`Atlas`), 모양(`Mold`), 자세와 손(`Pose`), 이름표 추리기(`Tags`)
- `App/` 공간에 세우는 것: 앱과 손짓(`CloudMapApp`), 무대(`Stage`), 이름표 종이(`Card`), 머리글, 상세 판
- `samples/` 샘플과 그것을 짓는 코드
- `Tests/` 샘플의 앞뒤, 자세, 이름표

## 정한 것

- **창도 볼륨도 아닌 몰입 공간**: 볼륨은 테두리에서 잘려 키우거나 세울 수 없고, 창은 평평합니다.
- **좌우와 위아래 두 축으로만 돕니다**: 지도가 옆으로 눕지 않아 놓을 때 튀거나 뒤집히지 않습니다.
- **한 손은 돌리기, 옮기기는 막대**: 가장 자주 하는 일에 가장 쉬운 손짓을 줍니다.
- **이름표는 눈에서 본 각도로 자리를 다툽니다**: 고른 것과 문제 있는 것이 먼저고, 한 번에 34개까지입니다.

AWS, Oracle Cloud, Google Cloud, Azure 와 그 서비스 이름은 각 회사의 상표이며, 이 앱은 그 회사들과 관계가 없습니다.

## 라이선스

[The Unlicense](LICENSE). 누구나 어떤 목적으로든 자유롭게 쓸 수 있습니다.
