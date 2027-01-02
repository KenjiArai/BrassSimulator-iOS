# BrassSimulator — iOS Working Skeleton

2027-01-02 / 0.1.0 — デモモードの最初の実装。設計書は 0.3 Draft。

楽曲の実音・運指・アンブシュアを連動させる金管楽器練習用のiPhoneアプリ。
ゲーム・採点は対象外。16種類の既存楽器JSONと練習用Score JSONを内蔵する。

## Macで開く

1. `BrassSimulator.xcodeproj` をXcodeで開く。
2. SwiftUI / iOS 17.0以上。Xcode 16.4以降を想定。外部パッケージ不要（CoreはローカルSwift Package）。
3. SchemeをBrassSimulator、DestinationをiPhoneシミュレータにしてRun。
4. 実機ではSigning & CapabilitiesでTeam・必要ならBundle Identifierを自分の設定に変更する。

コマンドでの確認（Mac / Xcode環境）:

```sh
swift test --package-path Core
xcodebuild -project BrassSimulator.xcodeproj -scheme BrassSimulator \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

プロジェクトファイルは同梱済み。通常は生成スクリプトを実行する必要はない。

## XCUITestを実機で実行する

1. iPhoneをMacに接続し、iPhoneのデベロッパモードを有効にする。
2. プロジェクトルートの `Signing.local.xcconfig` に `DEVELOPMENT_TEAM = 自分のチームID` を設定する。アプリとテストランナーがこのローカル設定を使う。Xcodeの **Signing & Capabilities** で両ターゲットに同じTeamを選ぶ方法もある。設定したTeamで署名できない場合は、アプリとUIテストに利用可能なBundle Identifierを指定する。
3. 共有スキーム **BrassSimulator** を選び、実行先を接続したiPhoneにする。**Product → Test（⌘U）** で `BrassSimulatorUITests` を実行する。

`DemoPlaybackTests` は、内蔵楽曲で楽器切替、再生、一時停止中の位置保持、再開、停止、自然終了を確認する。結果とスクリーンショットはXcodeのReport Navigatorに残る。

非対話の `xcodebuild test` では、テスト終了後の詳細診断が管理者認証を要求し、`CoreDeviceCLISupport.DiagnoseError error 0` が出ることがある。詳細診断が不要な実行では、Xcode 27.2で `-collect-test-diagnostics never` を指定できる。

```sh
xcodebuild -project BrassSimulator.xcodeproj -scheme BrassSimulator \
  -destination 'platform=iOS,id=IPHONE_UDID' \
  -collect-test-diagnostics never test
```

## 今回動かすことを意図した範囲

- 起動して内蔵楽曲を読み込み、16種類の楽器を選択。
- 楽曲と楽器からPerformanceTimelineを生成（別個のノーツJSONは不要）。
- 音符が上から下へ流れる。押下は青、開放は各バルブ独立の白。スライド位置・切替管に対応。
- 運指が理論値のみのノーツは黄色の破線、対応運指なしは黄色の警告ノーツ。その音符は保持する。
- アンブシュアメーターは下からグレー・青・緑・黄・白。値は実音MIDI音程から連続位置に変換。
- 音声は音程を簡易合成し、演奏時間・表示をAVAudioPlayerNodeのサンプル時計に合わせる。
- 再生・一時停止・停止。休符は無音、メーターバー非表示。画面終了・非アクティブ化時は停止または一時停止。
- 内蔵練習フレーズは6音、120→90→140 BPM、休符を含め約3.929秒。

## 設計・データ

- [基本設計 0.3](docs/BrassSimulator_BasicDesign.md)（要件、Epic、データ、フロー、テスト計画、今回の実装との差分）
- [デモモード詳細設計](docs/Demo_LogicDesign.md)（日本語の処理定義、実装・テストとの対応）
- [デモモードのシーケンス図](docs/Demo_SequenceDiagrams.md)（演奏準備、再生と同期、一時停止・再開・停止）
- [実装状況と検証](docs/ImplementationStatus.md)
- [楽曲JSON Schema](docs/schemas/score.schema.json)
- [楽器JSON Schema](docs/schemas/instrument.schema.json)
- [楽器マスタの説明](docs/InstrumentMasters.md)
- [開発ポリシーの参照先とCodex向けSkill](AGENTS.md)

同梱の楽曲ソースは `App/Resources/Scores/sample_001.json`。現段階では開発者がこのファイルを編集することで短い練習フレーズを差し替えられる（アプリ内編集ではない）。再利用するJSONは個人作成・利用権限のあるデータを使用する。

## 構成

```
BrassSimulator/
├── BrassSimulator.xcodeproj/
├── App/
│   ├── BrassSimulatorApp.swift
│   ├── Application/Demo/          # View / Presenter / Assembler
│   ├── Data/
│   │   ├── Score/                # JSONデコード・Repository実装
│   │   ├── Instrument/           # 楽器のRepository実装
│   │   └── Playback/             # AVFoundation / PCM合成
│   └── Resources/
│       ├── Instruments/          # 16 JSON
│       ├── Scores/
│       └── Localizable.xcstrings
├── Core/
│   ├── Package.swift
│   ├── Domain/                   # Entity / UseCase / 外部境界のprotocol
│   │   ├── Score/
│   │   ├── Instrument/
│   │   └── Playback/
│   └── Tests/                    # XCTest（8テスト）
├── UITests/                      # XCUITest（デモ画面）
├── Signing.xcconfig              # 開発署名のローカル設定を読み込む
├── docs/
└── scripts/
```

CoreはFoundationのみで、SwiftUIやAVFoundationに依存しない。
AppはCoreへの依存をAssemblerで解決。

## 検証状況

ビルド、CoreのXCTest、シミュレータと実機での確認範囲は [実装・検証記録](docs/ImplementationStatus.md) を参照。

本バージョンは公開用の完成品ではない。MIDI取込み、アプリ内の楽曲編集・保存、複数パート、自動音域判断、ゲーム、楽器固有音色、シーク・速度変更、実際の音声出力と表示の遅延測定は未実装。

## ライセンス

[MIT License](LICENSE)
