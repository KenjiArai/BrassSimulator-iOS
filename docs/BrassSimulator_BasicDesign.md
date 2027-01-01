# BrassSimulator — デモモード・楽曲管理 要件定義・基本設計

- 版: 0.3 Draft / 2027-01-02
- 状態: 設計レビュー用。Working Skeleton 0.1.0の実行結果は [実装・検証記録](ImplementationStatus.md) を参照。
- 対象: iOS / Swift（スマートフォン縦持ち）
- 参照: [開発ポリシー](../AGENTS.md)（Overview 0.14 Draft）、BrassSimulatorMasters.zip（schemaVersion 1、16楽器）、これまでの試作・対話。
- 本書は要求・構造・代表処理の原本候補。承認後に Git で管理し、人間の調整も同じ履歴に記録する。

## 実装状況

本書は目標設計を保持した資料であり、記述した全機能が実装されたわけではない。実際のディレクトリ・初版の判断・要件別進捗・未検証項目は [README](../README.md) と [ImplementationStatus](ImplementationStatus.md) を参照。JSONの機械可読定義は [Score Schema](schemas/score.schema.json)、[Instrument Schema](schemas/instrument.schema.json) に同梱する。

## 1. 要求と対象範囲

**目的**: 金管楽器の音、運指、発音音程の変化を同時に確認し、楽譜に沿った演奏の理解・練習を支援する。MIDIを基礎に利用者が楽曲を取り込み、簡素に生成・編集・保存できることも対象とする。

要件の状態: 合意 = 会話で明示、提案 = 設計上の推奨（承認前）、保留 = 詳細の判断が必要。

| ID | 利用者の要求 | 状態 | 受入条件（提案を含む） |
|---|---|---|---|
| R01 | 楽譜に沿った自動演奏 | 合意 | 楽譜から音程、開始位置、長さを保持する。停止・休符・終了時は無音。 |
| R02 | 楽器の選択 | 合意 | 選択した楽器に基づく運指・音色・記譜音を反映する。楽譜原本の実音は変更しない（提案）。 |
| R03 | 運指の可視化 | 合意 | スマホ縦向き、ノーツが上から下へ流れる。押下レーンは青、開放は全バルブレーンに独立した白ノーツ。長さは音価、休符は空白。 |
| R04 | アンブシュアの可視化 | 合意 | メーターの位置は無段階の発音音程に対応し、同じ倍音の異なる音程も別位置。下からグレー、青、緑、黄、白の連続グラデーション。 |
| R05 | 音と表示の同期 | 合意 | 音声、運指、メーターは同じ演奏タイムラインを参照する。再生速度変更・シーク後も同じ時点を参照する（後続Unit）。 |
| R06 | 練習用の再生制御 | 提案 | 再生、一時停止、先頭から再生、シーク、速度変更。区間リピートは後続候補。 |
| R07 | 楽器固有情報の管理 | 合意 | JSONで基音、移調、運指機構、バルブ、ポジション、切替管、補正運指を定義。音域制限なし。 |
| R08 | 実現困難な音符の保持 | 合意 | 対応運指がなくても音符を消さず警告ノーツを表示。音源が鳴らせる場合は原音程で再生する（提案）。 |
| R09 | 演奏表現 | 提案・後続 | しゃくり、リップスラー、トリル、ビブラート等。元の楽譜を保持し、演奏表現を別で扱う。 |
| R10 | MIDIを取り込んで楽曲にする | 合意 | 元の音程、開始tick、長さ、強弱、テンポ・拍子の変更を共通Scoreに正規化する。未対応イベントは通知する。 |
| R11 | 簡易データから楽曲を作る | 合意 | 最小限の音程・音長・休符・テンポから完全なScoreを生成する。 |
| R12 | 手入力・編集・保存 | 合意 | 楽曲を入力・編集し、JSONに保存・再読込できる。手入力UIの詳細は提案。 |
| R13 | 人間が読みやすい楽曲JSON | 合意 | notesに音符・休符・bpmを演奏順に記述する。テンポ変更は時間を消費せず、それ以降に適用。明示tick等は設計提案。 |

今回の対象外: ゲーム・採点、手動演奏、マイクによる判定、アカウント・クラウド共有。将来のためのゲーム用型・モード切替機構を先行実装しない。
MIDIを優先する。複数パートの演奏範囲、音源、画面分割、変速等の細かい仕様は §10 の確認事項参照。

## 2. Epic・Scene・基本導線

| Epic | 提供価値 | 要求 | 初期の範囲 |
|---|---|---|---|
| E01 Score | 楽曲を選択・生成・編集・保存する | R01/R10–R13 | 内蔵の短い練習フレーズを使用。共通JSONを確立し、MIDI読込・簡易生成・手入力・保存をUnitで追加 |
| E02 Instrument | 楽器に合った運指を知る | R02/R07/R08 | 既存マスタのB♭トランペットから開始。16種へ段階展開 |
| E03 Demo | 音・運指・音程を同期して見る | R03/R04/R05/R06 | 主画面と最小再生制御 |
| E04 Expression | 奏法を理解する | R09 | 後続。最初のSkeletonに入れない |

SceneはSkeletonではDemoのみ。Score機能の追加時にScoreSelectionとScoreEditorを設ける案。楽器選択はシート等を候補とする。外部ファイル選択はシステムUIを活用する。画面遷移時はDemoの音声を止める。

```mermaid
flowchart TD
  A[起動] --> D[SC01 Demo]
  D -->|楽曲を選択：後続| S[SC02 ScoreSelection]
  S -->|MIDI取込| F[システムファイル選択]
  F -->|選択・取消| S
  S -->|新規・編集| E[SC03 ScoreEditor]
  E -->|保存・取消| S
  S -->|選択・取消| D
  D -->|楽器を選択：後続| I[楽器選択]
  I -->|選択・取消| D
  D -->|再生・停止・シーク| D
```

SC01の構成:

- 上: 楽器・楽譜名、テンポ。
- 中: 左に無段階アンブシュアメーター、中央に音名、右に運指ロール。レーン数は楽器の操作機構から生成。
- 下: 固定判定ライン、現在の運指、再生操作、進捗、速度。
- ノーツの描画はSpriteKit候補、UIはSwiftUI候補。最初はSwiftUI Canvasでも代表動作を確認し、計測で判断する。いずれもViewの詳細でありDomain契約変更を伴わない。
- 音名は記譜音の表示を初期提案とする。内部・音源は実音MIDI。

SC02（後続）: 保存済み／内蔵楽曲の一覧、MIDIファイルの取込、簡易生成、楽曲の新規作成・編集への導線。読込・取込失敗時は一覧を維持する。
SC03（後続）: 音程×時間のピアノロール、音符追加・移動・長さ調整・削除、テンポ・拍子・強弱のイベント編集。運指編集ではなく楽曲編集を担う。保存・取消を区別し、未保存変更がある場合の離脱処理は別途確認する。

## 3. データ・Entity設計

### 3.1 楽譜と演奏情報の分離

```mermaid
flowchart LR
  S[Score / Track / ScoreEvent / Note] --> T[PerformanceTimeline]
  I[Instrument / Fingering] --> T
  T --> N[PerformanceNote]
  T --> A[PlaybackSnapshot]
  N --> P[DemoViewState]
  A --> P
```

| Entity | 意味・内部ルール |
|---|---|
| Pitch | 実音MIDI（C4=60）。音程差、実音と記譜音の移調。音程変化は小数MIDIで表現可能とする。 |
| Note | ID・実音Pitch・開始tick・duration・実効Velocity。楽器を知らない。 |
| ScoreEvent | note / rest / tempo / velocity / timeSignature。意味ごとに区別。絶対tickへ正規化。 |
| Track | ID、名前、MIDIチャンネル・音色情報、ScoreEvent列。 |
| Score | ID、タイトル、PPQ、Track列、導出したテンポ／拍子の時間軸。演奏・楽器切替によって原本を変更しない。編集では新しい版を作って保存する。 |
| Instrument | ID、基音、移調、操作機構、管、補正運指。管・バルブから倍音候補を導出する。 |
| Fingering | 発音機構に対応した運指。バルブ集合（空集合＝開放）、またはスライドポジション。切替管のIDを保持。 |
| PerformanceNote | 元Note ID、実音Pitch、開始秒・音長、運指解決結果。楽譜原本とは独立。 |
| PerformanceTimeline | 演奏開始からの基準秒を用いた時系列。タイムラインから任意時点の演奏ノーツを取得。音源・画面双方が同じ時刻を利用。 |
| PlaybackSnapshot | 再生セッション識別子、位置（基準秒）、状態、速度。SDK固有型を含めない。 |

正常な楽譜音程であっても楽器に適切な運指がないことを理由にNoteを変更・削除しない。
不正な形式、MIDIとして不正な整数音程、負の音長等は楽譜の解析・検証エラーとし、楽器との不適合とは区別する。
初期は単一パート・単音。テンポ変更は共通Score JSONの基本仕様として対応する。複数パート・重音を再生する範囲は後続で判断する。未対応の入力は説明し、黙って音符を落とさない。

### 3.2 楽曲JSON（Score保存形式、schemaVersion 1 Draft）

MIDIのPPQ（四分音符あたりの分解能）、実音MIDIノート番号、Velocity、テンポ・拍子を基本にする。MIDIの生イベント列をそのまま保存するのではなく、Note On/Offを1つの音符にまとめる。音符・休符・テンポ・拍子・強弱を同じ `notes` 配列内に記述する。配列名は利用者の要求に合わせて `notes`、Domain側の型名は `ScoreEvent` とする。ルートに独立したtempos配列を重複保持しない。

**例（オリジナルの動作確認用練習フレーズ。既存曲ではない）**

```json
{
  "schemaVersion": 1,
  "id": "sample_001",
  "title": "Scale Practice",
  "ticksPerQuarterNote": 480,
  "tracks": [
    {
      "id": "track_001",
      "name": "Trumpet",
      "channel": 0,
      "program": 56,
      "notes": [
        { "bpm": 120 },
        { "timeSignature": [4, 4] },
        { "velocity": 80 },
        { "pitch": 58, "duration": 480 },
        { "pitch": 60, "duration": 480 },
        { "pitch": 62, "duration": 240 },
        { "pitch": 63, "duration": 240 },
        { "bpm": 90 },
        { "rest": 480 },
        { "velocity": 95 },
        { "pitch": 65, "duration": 960 },
        { "bpm": 140 },
        { "pitch": 67, "duration": 480 }
      ]
    }
  ]
}
```

| 項目 | 型・条件（初期提案） |
|---|---|
| schemaVersion | 整数。現案は1のみ |
| id / title | 空でない文字列。保存時、楽曲IDは安定した識別子 |
| ticksPerQuarterNote | 正整数。簡易生成で省略された場合は480 |
| tracks | トラック配列。IDの重複不可 |
| track.id / name | 空でない文字列 |
| track.channel | 省略可。記録する場合は0〜15 |
| track.program | 省略可。記録する場合は0〜127、GMの音色情報等を保持するための項目。楽器マスタのIDではない |
| track.notes | イベントの配列。空の楽譜は編集中として保持できるが、発音イベントがない場合は再生不可の案 |
| note.id | 省略可。永続化する編集済みNoteには安定IDを付与する案 |
| tick | 省略可、0以上の整数。先頭からの絶対位置（詳細は下記） |

各イベントは次のいずれかの意味を持つ。1要素に複数の種類を混在させない。

| 種別 | JSONの例 | 意味 | カーソル進行 |
|---|---|---|---|
| 音符 | `{"pitch":58,"duration":480}` | pitch=0〜127の整数、duration=正の整数tick | 音長分 |
| 休符 | `{"rest":480}` | 正の整数tickの無音区間 | 休符長分 |
| テンポ | `{"bpm":90}` | 正の有限値。現在位置以降の速度 | 0 |
| 拍子 | `{"timeSignature":[3,4]}` | 正整数の分子、2の累乗の分母 | 0 |
| 強弱 | `{"velocity":95}` | 1〜127の整数。以降の音符の発音強度 | 0 |

音符のpitchは実音。楽器選択で変えない。B♭トランペットの表示で記譜C4になる実音B♭3は58。MIDIのvelocity=0のNote Onは取込時にNote Offとして処理し、正式な音符のVelocity 0にはしない。音程の実用性は楽器ごとの警告判定とする。

**順次入力の解釈**

- 各トラックのカーソルを0 tickに初期化。テンポ120、拍子4/4、Velocity80を省略時の初期値とする案。
- tickを省略したイベントはカーソルの現在位置で開始する。音符・休符だけが時間を消費する。bpm等は、その位置から適用される。強弱はトラック内、テンポ・拍子は楽曲全体の値。
- イベント開始時刻の昇順を維持し、同時刻では明示した状態変更が同じ時刻から適用されるよう正規化する。同一tick、同じスコープの矛盾する状態値はエラーとする（同値は統合候補）。
- 編集やMIDI取込みで必要な場合だけ `tick` を明示できる案。明示位置はカーソルより前でもよい（直前の長音の途中のテンポ変更、重なるNoteの保持のため）。ただし解決済み開始位置は非減少順で並べ、音符・休符の後はカーソルをmax(現在位置, 開始位置+長さ)、状態変更の後はmax(現在位置, 開始位置)とする。明示tickは絶対位置であり、追加の時間を消費する値ではない。時刻順に入力できない場合は取込側で正規化してからJSON化する。
- 複数トラック対応時には最初のトラックをテンポ・拍子の記述先とする案。他トラックに矛盾するテンポ・拍子を重複保存しない。MIDI取込み元の各トラックのグローバルイベントを集め、正規化して先頭トラックのnotes内に絶対tick付きで配置する。単一トラックではその場に普通に差し込める。
- 最初のSkeletonでは1トラック・単音。JSONのデータ構造ではトラック・重なりを保持できるが、複数トラックや重音の演奏対応は後続。未対応データを無断で削除・単音化しない。

テンポ変更が長音の途中に入る例（tick明示、手入力で通常は不要）:

```json
[
  { "bpm": 120 },
  { "pitch": 58, "duration": 960 },
  { "tick": 480, "bpm": 60 },
  { "pitch": 60, "duration": 480 }
]
```

480 tickまで120 BPM、480 tickから60 BPM。最初の音は0秒から1.5秒まで、次の音は1.5秒から2.5秒まで。開始秒と終了秒をそれぞれ全曲のテンポマップで算出し、音長全体に開始時のBPMだけを適用しない。

**時間変換**

- tickは譜面上の位置。テンポの各区間で秒間隔 = tick差 / PPQ × 60 / BPM。
- テンポ変更位置を境に積分し、先頭からの基準秒に変換する。終了秒も独立に変換する。拍子は小節線・拍の表示に使用し、秒換算そのものには使用しない。
- 演奏速度1.0倍以外は基準タイムラインに対する速度係数として別管理する。元のbpmやNoteを書き換えない。
- MIDI由来の精密なテンポ値の保持・書出しは、BPMの丸めによる累積誤差を検証して決定する。初期形式はBPMを数値で保持し、表示時のみ必要な桁に丸める案。

**補足: 楽曲終了位置** — 最後の休符も曲長に含める。明示された末尾休符以降に音を追加しない。空曲・休符のみの曲の再生操作は要確認（初期は再生不可を推奨）。

### 3.2.1 楽曲生成の3経路

```mermaid
flowchart TD
  M[MIDIファイル] --> I[ImportScoreUseCase]
  Q[簡易データ] --> C[CreateScoreUseCase]
  E[ScoreEditor] --> C
  I --> S[Score / 正規化済みイベント]
  C --> S
  S --> W[SaveScoreUseCase]
  W --> R[EditableScoreRepository]
  R --> J[Score JSON]
  J --> G[GetScoreUseCase]
  G --> S
```

- MIDI取込み: PPQ・トラック・Note On/Off・デルタタイム・テンポ・拍子・Velocity・初期program/channelを読込。デルタタイムから絶対tickへ変換し、Note On/Offを照合して Note + duration を生成する。元の演奏時刻を守り、必要箇所に明示tickを付ける。Note Off欠落等の不正入力、PPQ以外の時間形式、対応しない制御イベント・複数パートの扱いは明示して検証する。Pitch Bend、Control Change、途中のProgram Change、SMPTE形式などの完全再現やMIDIへの往復変換は後続判断。原本のMIDIファイルを別保管するかは未決。
- 簡易入力: pitchとbeats、休符、bpm等の少数項目から生成。beats × PPQが整数tickに変換できるか検証し、丸めによる音長変化を黙って行わない。共通Score形式に正規化する。再生用に別形式を作らない。
- 手入力・編集: 音程×時間のピアノロールで音符追加、移動、音長変更、削除。テンポ／拍子／強弱イベントも時系列で入力・編集する。表示は記譜音か実音かを区別し、保存Pitchは実音。変更は編集用の値のコピーへ反映し、保存成功後に正式Scoreを更新する。再生中の同一Scoreは読込み済みタイムラインのまま保持する（新しい版は次回ロード時、提案）。

簡易入力例（正式保存形式に変換する前の入力であり別の保存形式ではない）:

```json
{
  "title": "Practice",
  "notes": [
    { "bpm": 120 },
    { "pitch": 58, "beats": 1 },
    { "pitch": 60, "beats": 0.5 },
    { "pitch": 62, "beats": 0.5 },
    { "bpm": 90 },
    { "restBeats": 1 },
    { "pitch": 65, "beats": 2 }
  ]
}
```

### 3.2.2 Score Entityと楽器・演奏設定の境界

ScoreはJSONの形そのものではなく正規化したDomain Entityとして扱う。ScoreEventはnote / rest / tempo / velocity / timeSignature のenum。TrackはID、名前、イベント列を保持し、イベントは絶対tickで参照可能。Noteは元ID、実音Pitch、開始tick、duration、実効Velocityを保持。ScoreはPPQと全トラック・全曲のテンポ／拍子の意味を管理する。正規化したテンポマップはScoreイベント列から導出し、別原本として保存しない。

演奏設定（保存方式・UIは提案）:

```json
{
  "scoreId": "sample_001",
  "trackId": "track_001",
  "instrumentId": "trumpet_bb",
  "playbackRate": 1.0
}
```

この設定だけを変え、Scoreのpitchやdurationを変更しない。MIDI音色番号からBrassSimulator楽器マスタへは暗黙に確定変換しない。音源の選択と楽器マスタの物理特性も独立させる。


### 3.3 楽器マスタ

既存の16 JSONを原本候補とし、未承認の形式変更は行わない。Resourceからの読込み形式とDomainのEntityは分離する。

例（既存JSONから項目を抜粋。全内容ではない）:

```json
{
  "schemaVersion": 1,
  "id": "trumpet_bb",
  "basePitch": 46,
  "transposition": -2,
  "mechanism": "valve",
  "valves": [
    {"id": 1, "semitones": -2},
    {"id": 2, "semitones": -1},
    {"id": 3, "semitones": -3}
  ],
  "tubes": [{"id": "main", "basePitch": 46, "triggerPressed": false}],
  "fingeringOverrides": [
    {"pitch": 67, "fingerings": [
      {"valves": [1, 2], "harmonic": 4},
      {"valves": [3], "harmonic": 4}
    ]}
  ]
}
```

移調は sounding - written。例えばB♭管の記譜C4は実音B♭3（58）。音源は58を再生する。

| 機構 | 表示・計算 |
|---|---|
| 3/4バルブ | 各バルブを独立レーンにする。空集合なら各レーンに白ノーツ。 |
| ダブルホルン | 管切替レーン追加候補。選択管の基音で計算する。切替管レーンの表示色は未決。 |
| トロンボーン | スライドポジションを表示する。7レーン方式は試作案であり正式UIは保留。F管のポジションは暫定公称値。 |

### 3.4 運指の導出（Instrument Entity）

1. 該当する補正運指を優先候補とする。
2. 定義がない場合、管・操作の組合せごとの理論上の基音を求める（最初は公称半音差を使用）。
3. 要求Pitchと基音から第n倍音の候補を逆算する。音程式: base + shift + 12 × log2(n)。近傍の正整数次数を検討するため、楽器別最大・最小音域を固定する必要はない。
4. 平均律との差を保持し、候補がある場合は選択規則により運指を決める（初期はマスタ記述順、次に理論誤差・簡単な運指順の決定的な選択を提案）。
5. 候補がない又は未検証である場合も音程を保持する。

判定結果の案:

- defined: マスタに候補あり（外部運指表での照合済みを意味しない）。
- theoretical: 理論上の候補のみ。実用性は未検証。
- unresolved: 対応候補なし。開放とは別。
- 不正マスタは読込みエラー。運指なしに変換して握り潰さない。

一致許容差、推奨替え指の優先、特殊・高音域の警告基準は未決。高い倍音を理論上導出できても実際に発音可能という保証はない。警告の表現は「運指未確認」「対応運指なし」のように事実に即したものとする。音域の制限は追加しない。

### 3.5 表示状態

DemoViewState（DemoPresenter.swift内に定義する案）:
- 画面状態: loading / ready / failed。
- readyにおける選択済みScoreとInstrumentの表示情報、PerformanceTimelineから作ったノーツ描画情報、PlaybackSnapshot、メーターの表示状態。
- Playback状態は stopped / playing / paused / finished（エラーは別途通知・状態へ反映する）。
- 画面Stateの所有はDemoPresenterひとつ。Viewは整合したSnapshotを購読し描画する。独自の再生位置や業務状態を持たない。
- ノーツはレーン、開始時間、長さ、音名、表示種別（open/pressed/warning）に変換する。休符時には表示中の音名・現在運指を消す。
- メーター位置は小数MIDIを表示上の上下限で正規化する。メーター範囲は楽曲内の最小・最大音程に余白を加え固定する案（単音曲は安全な幅を設ける）。表示範囲と演奏可能範囲を混同しない。
- 休符では位置バーを非表示又は減光（初期推奨は非表示）。任意の滑らかなアニメーションによって誤った音程を表示しない。しゃくり・ビブラート導入後は実際の演奏Pitchの曲線を参照する。

## 4. モジュール構成・ディレクトリ

物理ターゲットは従来の方針に沿いApp + Coreを提案。CoreはDomain、AppはApplicationとData、Coreへの逆依存なし。最初から多数のSwift Packageには分けない。以下は新規作成の候補で、既存Xcodeプロジェクト調査後に確定。括弧内は後続Unitの追加候補。

```text
BrassSimulator/
├── BrassSimulator.xcodeproj
├── App/
│   ├── Application/
│   │   ├── Demo/
│   │   │   ├── DemoView.swift
│   │   │   ├── DemoPresenter.swift
│   │   │   ├── DemoAssembler.swift
│   │   │   ├── DemoRouter.swift
│   │   │   ├── PrepareDemoPresenter.swift
│   │   │   └── FingeringRollView.swift
│   │   └── Score/                       # 後続
│   │       ├── ScoreSelection/
│   │       │   ├── ScoreSelectionView.swift
│   │       │   ├── ScoreSelectionPresenter.swift
│   │       │   ├── ScoreSelectionRouter.swift
│   │       │   └── ScoreSelectionAssembler.swift
│   │       └── ScoreEditor/
│   │           ├── ScoreEditorView.swift
│   │           ├── ScoreEditorPresenter.swift
│   │           ├── ScoreEditorRouter.swift
│   │           └── ScoreEditorAssembler.swift
│   ├── Data/
│   │   ├── Score/
│   │   │   ├── BundledScoreRepository.swift
│   │   │   ├── (LocalScoreRepository.swift)
│   │   │   └── (MIDIFileImportService.swift)
│   │   ├── Instrument/
│   │   │   └── LocalInstrumentRepository.swift
│   │   └── Playback/
│   │       ├── AudioPlaybackService.swift
│   │       └── AudioEngineWrapper.swift
│   ├── Resources/
│   │   ├── Instruments/            # 既存16 JSON
│   │   ├── Scores/                 # オリジナル練習用固定データ
│   │   └── Localizable.xcstrings
│   └── BrassSimulatorApp.swift
├── Core/
│   └── Domain/
│       ├── Score/
│       │   ├── Score.swift         # Track, Note, Tempo, Pitch, ScoreEventを関連配置
│       │   ├── ScoreRepository.swift
│       │   ├── GetScoreUseCase.swift
│       │   ├── (ListScoresUseCase.swift)
│       │   ├── (ScoreImportService.swift)
│       │   ├── (ImportScoreUseCase.swift)
│       │   ├── (CreateScoreUseCase.swift)
│       │   └── (SaveScoreUseCase.swift)
│       ├── Instrument/
│       │   ├── Instrument.swift    # Fingering, Valve等を関連配置
│       │   ├── InstrumentRepository.swift
│       │   └── GetInstrumentUseCase.swift
│       └── Playback/
│           ├── PerformanceTimeline.swift  # PerformanceNote等を関連配置
│           ├── PlaybackService.swift       # PlaybackSnapshot等を関連配置
│           ├── CreatePerformanceTimelineUseCase.swift
│           ├── StartPlaybackUseCase.swift
│           ├── PausePlaybackUseCase.swift
│           ├── StopPlaybackUseCase.swift
│           └── (SeekPlaybackUseCase.swift / ChangePlaybackRateUseCase.swift)
├── AppTests/
│   ├── Application/Demo/
│   └── Data/{Score,Instrument,Playback}/
├── CoreTests/
│   └── Domain/{Score,Instrument,Playback}/
└── docs/
    └── BrassSimulator_BasicDesign.md
```

Application内はEpic/Sceneで分類し、単一Sceneの同名2階層を作らない。Scene内に View/Presenter/Router サブフォルダを作らない。ViewState・Input・Outputは主Presenterに関連配置。定義ごとにファイルを増やさない。

### 4.1 コンパイル時の依存方向

```mermaid
flowchart TD
  subgraph APP[App]
    AS[DemoAssembler]
    V[DemoView / FingeringRollView]
    P[DemoPresenter]
    PR[PrepareDemoPresenter]
    R[DemoRouter]
    SR[BundledScoreRepository]
    IR[LocalInstrumentRepository]
    AP[AudioPlaybackService]
    W[AudioEngineWrapper]
    AS -.->|生成・注入| V
    AS -.-> P
    AS -.-> PR
    AS -.-> R
    AS -.-> SR
    AS -.-> IR
    AS -.-> AP
    AS -.-> W
    V -->|Input / Output契約| P
    P -->|利用側のInput契約| PR
    P -->|Router契約| R
    AP --> W
  end
  subgraph CORE[Core / Domain]
    GS[GetScoreUseCase]
    GI[GetInstrumentUseCase]
    CT[CreatePerformanceTimelineUseCase]
    PC[再生制御UseCase群]
    S[ScoreRepository契約]
    I[InstrumentRepository契約]
    PS[PlaybackService契約]
    E[Entities]
    GS --> S
    GI --> I
    PC --> PS
    CT --> E
    S --> E
    I --> E
    PS --> E
  end
  PR --> GS
  PR --> GI
  PR --> CT
  P --> PC
  SR -.->|実装| S
  IR -.->|実装| I
  AP -.->|実装| PS
  W --> OS[AVFoundation等]
  SR --> FILE[Bundle / JSON]
  IR --> FILE
```

継続通知はPlaybackServiceの購読契約を用いて、再生開始UseCaseが返すセッションとともにPresenterへ渡す。Core側にUIKit、SwiftUI、SpriteKit、AVFoundation、Bundleファイルの形式を持ち込まない。
具体的なSDKは候補であり、対象OS・API・ライセンスは未確認。ラッパーは音源・時計の外部境界として必要な場合のみ設ける。単純なJSON読込みのためのServiceは追加しない。

### 4.2 楽曲管理の追加構造（後続）

```mermaid
flowchart TD
  subgraph APP[App]
    SV[ScoreSelectionView] --> SP[ScoreSelectionPresenter]
    EV[ScoreEditorView] --> EP[ScoreEditorPresenter]
    SP --> SR[ScoreSelectionRouter]
    EP --> ER[ScoreEditorRouter]
    LS[LocalScoreRepository]
    MI[MIDIFileImportService]
    MI --> FILE[MIDI読込・外部API]
    LS --> JSON[JSONファイル]
  end
  subgraph CORE[Core]
    L[ListScoresUseCase]
    I[ImportScoreUseCase]
    C[CreateScoreUseCase]
    S[SaveScoreUseCase]
    R[EditableScoreRepository契約]
    M[ScoreImportService契約]
    E[Score Entity]
    L --> R
    I --> M
    C --> E
    S --> R
    R --> E
    M --> E
  end
  SP --> L
  SP --> I
  SP --> S
  EP --> C
  EP --> S
  LS -.->|実装| R
  MI -.->|実装| M
```

MIDIFileImportServiceがファイル読込み・MIDI解析という外部能力を直接実現する候補。選択ファイルへのアクセス許可の取得・解放や固有エラー変換はData境界で行う。SDK選定後に明確な独立責務があればWrapperを追加するが、単なる中継層は作らない。Repositoryは楽曲データの取得・一覧・保存のみ担当し、演奏タイムライン生成を担当しない。

### 4.3 責務・Assembler結線

| 生成対象 | 注入先 / 所有 | Scope・破棄 |
|---|---|---|
| DemoView | DemoPresenter Input/Output | Screen。タッチ・描画のみ |
| DemoPresenter | PrepareDemoPresenterの契約、再生制御UseCase群、Router契約 | Screen。ViewStateとTaskを単独所有 |
| PrepareDemoPresenter（struct候補） | GetScore/GetInstrument/CreatePerformanceTimelineの公開契約 | Screen。状態・Output・Taskを別途保持せずreturn/throw |
| DemoRouter | エラー表示、選択UIの提示（後続） | Screen。Presenterからの指示のみ実行 |
| 各GetUseCase | 対応するRepository | Screen |
| CreatePerformanceTimelineUseCase | 必要なEntityのみ | 無状態 |
| Start/Pause/Stop（後続Seek/ChangeRate）UseCase | 同一のPlaybackService実体 | Screen。セッションを共有 |
| BundledScoreRepository / LocalInstrumentRepository | 必要なBundle URL等（Assembler供給） | 読取り専用。初期はキャッシュ・Singletonなし |
| AudioPlaybackService | AudioEngineWrapper（必要な場合） | Screen。同一のエンジン・再生時刻を所有。直列化 |
| AudioEngineWrapper | SDKインスタンス | Screen。停止・リソース解放 |
| ScoreSelectionView / ScoreSelectionPresenter / Router | Scene用Assemblerが生成、List/Import/SaveUseCaseを注入 | Screen。ファイル選択・結果表示・Taskを所有 |
| ScoreEditorView / ScoreEditorPresenter / Router | Create/SaveUseCaseを注入 | Screen。編集中のScoreを所有 |
| LocalScoreRepository | Demo・Score管理で利用する契約へAppのAssemblerから注入 | Application候補。同一の保存先へのアクセスを直列化。内蔵Scoreも読込可能。 |
| MIDIFileImportService | ImportScoreUseCaseへ注入 | Screen又は無状態。外部ファイルアクセスを処理終了時に解放 |

Assemblerは生成・依存注入に限る。実行時にService LocatorやGlobal Singletonを導入しない。テストAssemblerでファイル・音源・時計・Router等の外部境界を差し替える。UseCaseや要件Presenterは原則実際の実装を利用する。

## 5. 基本設計 — 代表フロー

この節は設計時点の案。F01〜F03のWorking Skeletonにおける結線、処理順序、状態・例外の扱いは [デモモード詳細設計](Demo_LogicDesign.md) と [シーケンス図](Demo_SequenceDiagrams.md) を参照。

### F01 演奏準備（R01/R02/R07/R08）

```mermaid
sequenceDiagram
  participant V as DemoView
  participant P as DemoPresenter
  participant Q as PrepareDemoPresenter
  participant G as GetScoreUseCase
  participant SR as ScoreRepository
  participant I as GetInstrumentUseCase
  participant IR as InstrumentRepository
  participant T as CreatePerformanceTimelineUseCase
  participant R as DemoRouter
  V->>P: viewDidAppear()
  P-->>V: update(loading)
  P->>Q: prepare(scoreID, instrumentID)
  Q->>G: execute(scoreID)
  G->>SR: get(scoreID)
  SR-->>G: Score
  G-->>Q: Score
  Q->>I: execute(instrumentID)
  I->>IR: get(instrumentID)
  IR-->>I: Instrument
  I-->>Q: Instrument
  Q->>T: execute(score, instrument)
  T-->>Q: PerformanceTimeline
  alt 正常終了
    Q-->>P: PreparedDemo
    P-->>V: update(ready)
  else 失敗
    Q-->>P: throw
    P-->>V: update(failed)
    P->>R: showError
  else キャンセル
    Q-->>P: Cancellation
    Note over P: 終了済み画面に反映しない
  end
```

DemoPresenter.viewDidAppear — 日本語定義
```text
演奏準備中の表示状態を反映する

演奏準備処理を行う
演奏準備結果を表示状態に反映する

キャンセル時
    終了済み画面への状態反映を行わない
その他のエラー発生時
    エラー状態を反映する
    エラーダイアログを表示する

処理終了時
    画面所有の準備Taskを解放する
```

PrepareDemoPresenter.prepare — 演奏準備処理の詳細
```text
指定の楽譜を取得する
指定の楽器を取得する
演奏タイムラインを生成する
演奏準備結果を返す

エラー発生時
    発生したエラーをそのまま返す
```

CreatePerformanceTimelineUseCase.execute — 演奏タイムライン生成処理の詳細
```text
Scoreの全曲テンポマップを導出する

選択トラックの音符ごとに
    音符の開始tickと終了tickを基準秒に変換する
    音符の演奏開始時刻と長さを算出する
    楽器の運指候補を導出する
    運指の解決結果を付与する
    演奏用ノーツを生成する

演奏タイムラインを返す
```

Instrument Entityの内部計算を利用する。音程の修正や音符の削除を行わない。Working Skeletonで楽器が変更された場合は、音声を停止してから同じ内蔵楽譜と選択楽器を読み込み、タイムラインを再生成する。楽器変更時の後続の検討事項は §10 を参照。

### F02 再生開始・継続通知・終了（R03–R05）

```mermaid
sequenceDiagram
  participant V as DemoView
  participant P as DemoPresenter
  participant U as StartPlaybackUseCase
  participant S as PlaybackService
  participant W as AudioEngineWrapper
  participant R as DemoRouter
  V->>P: tappedPlay()
  P->>U: execute(timeline, position, rate)
  U->>S: start(request)
  S->>W: prepare and start scheduling
  alt 開始成功
    W-->>S: audio started / clock anchor
    S-->>U: PlaybackSession (initial snapshot + events)
    U-->>P: session
    P-->>V: update(playing)
    loop 再生中
      S-->>P: snapshot (audio clock position)
      P->>P: 現在ノーツ・音程・運指を導出
      P-->>V: update(snapshot)
    end
    alt 自然終了
      S-->>P: finished
      P-->>V: update(finished)
    else 再生中の失敗
      S-->>P: playback error (音声停止済み)
      P-->>V: update(error)
      P->>R: showError
    end
  else 開始失敗
    W-->>S: error
    S-->>U: throw
    U-->>P: throw
    P-->>V: update(ready / error)
    P->>R: showError
  end
```

DemoPresenter.tappedPlay — 日本語定義
```text
演奏を開始できる状態であることを確認する
再生開始処理を行う
再生セッションを保持する
再生状態を表示に反映する
再生イベントの購読を開始する

開始失敗時
    再生可能な状態に戻す
    エラーダイアログを表示する
```

再生イベント受信時
```text
現在の再生セッションの通知であることを確認する
再生タイムラインから通知時点の演奏ノーツを取得する
現在ノーツ、音名、運指、アンブシュア、進捗を表示状態に反映する

演奏終了時
    再生終了状態にする
    再生イベントの購読を終了する
再生中の失敗時
    音声停止済みであることを確認する
    エラー状態を反映する
    エラーダイアログを表示する
```

### F03 停止・一時停止・速度・シーク（R06、提案）

- tappedPause(): AudioPlaybackServiceの一時停止が成立してから、その確定位置を表示。音声は停止し、ロールは停止位置を保持。購読を終了し、再開時は保持位置から新しいセッションとして開始する。
- tappedStop(): 音声停止、購読解除、位置を先頭へ戻す案。自然終了は末尾のまま保持し、再生再開操作で先頭へ戻す案。
- changedPlaybackPosition(_:): 最終値を確定するときにシークを行い、確定位置から全出力を再評価する。演奏中にシーク先の長音の途中へ入った場合、その残りを発音する案。
- changedPlaybackRate(_:): 現在の曲位置を保ち、音程を変えず速度を変更する案。新しい時刻基準へ原子的に置換する。
- viewDidDisappear / background / audio interruption: 音声停止・購読終了・古い通知無効化を保証する。バックグラウンドは自動再開しない案。

エラーやキャンセル時にもサウンド・Task・購読を残さない。操作は直列化し、再生開始中の二重操作をガードする（画面側で操作無効化、Service側も重複開始を防止）。世代IDで停止前の通知が新セッションへ反映される競合を防ぐ。停止要求は準備・開始中にも有効な設計とする。

### F04 MIDI取込み・保存（R10/R12/R13、後続）

```mermaid
sequenceDiagram
  participant V as ScoreSelectionView
  participant P as ScoreSelectionPresenter
  participant R as ScoreSelectionRouter
  participant I as ImportScoreUseCase
  participant M as ScoreImportService
  participant S as SaveScoreUseCase
  participant D as EditableScoreRepository
  V->>P: tappedImport()
  P->>R: selectMIDIFile()
  alt 選択
    R-->>P: selected URL
    P->>I: execute(source)
    I->>M: importScore(from)
    M-->>I: normalized Score
    I-->>P: Score
    P->>S: execute(score)
    S->>D: save(score)
    D-->>S: saved Score
    S-->>P: saved Score
    P-->>V: update(list)
  else 取消
    R-->>P: cancelled
    Note over P: 更新なし
  end
  Note over P,R: 読込・保存失敗時は元の一覧を維持<br/>エラーを表示。キャンセルは通常エラーと区別
```

tappedImport — 日本語定義
```text
MIDIファイルを選択する

選択された場合
    MIDI取込処理を行う
    楽曲保存処理を行う
    楽曲一覧を更新する

選択が取り消された場合
    処理を終了する

エラー発生時
    元の一覧を維持する
    エラーダイアログを表示する
```

取込みに成功してから保存する。音符欠落を黙認しない。保存と既存楽曲の上書きを区別する（新しい楽曲は新IDを割り当てる提案）。取込が複雑化した場合に独立の要件Presenterへ処理を移すが、最初から必須にしない。

### F05 楽曲生成・手入力編集（R11/R12/R13、後続）

```mermaid
sequenceDiagram
  participant V as ScoreEditorView
  participant P as ScoreEditorPresenter
  participant C as CreateScoreUseCase
  participant S as SaveScoreUseCase
  participant D as EditableScoreRepository
  participant R as ScoreEditorRouter
  V->>P: changedNotes(draft)
  P->>C: execute(draft)
  C-->>P: Score or validation error
  P-->>V: update(draft / validation)
  V->>P: tappedSave()
  P->>S: execute(validated Score)
  S->>D: save(score)
  D-->>S: saved Score
  S-->>P: saved Score
  P->>R: closeEditor(savedID)
  Note over P,R: 保存失敗時は入力を保持し、エラーを表示
```

tappedSave — 日本語定義
```text
編集内容から楽曲を生成する
楽曲の妥当性を確認する

楽曲保存処理を行う
保存結果を反映する
編集画面を閉じる

エラー発生時
    編集内容を保持する
    エラーを表示する
```

簡易データ生成もCreateScoreUseCaseで正規化する。編集時の入力状態はScoreEditorPresenterが所有し、Entityに楽譜の不変条件を閉じ込める。保存の完了が得られるまで既存の正式楽曲を変更しない。キャンセル時の未保存内容の扱いは確認事項。

## 6. 公開契約（Swiftの概念定義）

View→PresenterのInputは同期func。「何が起きたか」で命名する。非同期操作ではテストが完了を待てるTaskなどを返してもよい。以下は基本設計の型・名前の案（コンパイル未検証）。

```swift
@MainActor
protocol DemoPresenterInput {
    @discardableResult
    func viewDidAppear() -> Task<Void, Never>
    @discardableResult
    func tappedPlay() -> Task<Void, Never>
    @discardableResult
    func tappedPause() -> Task<Void, Never>
    @discardableResult
    func tappedStop() -> Task<Void, Never>
    @discardableResult
    func viewDidDisappear() -> Task<Void, Never>
    // 後続: selectedScore, selectedInstrument,
    // changedPlaybackPosition, changedPlaybackRate
}

@MainActor
protocol PrepareDemoInput {
    func prepare(_ input: DemoPreparationInput) async throws -> PreparedDemo
}
```

DemoPresenter Output は更新した一貫したViewStateを継続的に通知する単一経路（update相当）。Combine等の観測機構はApp側の実装詳細に閉じる。要件Presenterに別Outputを作らない。PrepareDemoInputは利用側の契約。

Coreの主要契約:

| 型 | 公開操作 | 入出力・エラー |
|---|---|---|
| ScoreRepository | get(id:) | async throws → Score。不明ID・読込み・不正データを返す。Skeletonの読込専用契約 |
| EditableScoreRepository（後続） | list() / save(_:) とScoreRepository契約 | async throws → 一覧 / 保存済みScore。Bundle専用実装に保存を強制しない |
| ScoreImportService（後続） | importScore(from:) | async throws → 正規化済みScore。ファイル入力URLはFoundationの値として受け取りOS操作はData内。取込未対応・不正データを明示 |
| ListScoresUseCase（後続） | execute(_:) | async throws → 楽曲一覧 |
| ImportScoreUseCase（後続） | execute(_:) | async throws → Score。生成・検証の結果を返す。勝手に保存しない |
| CreateScoreUseCase（後続） | execute(_:) | throws → Score。簡易入力・編集案を正規化し検証する |
| SaveScoreUseCase（後続） | execute(_:) | async throws → 保存済みScore |
| InstrumentRepository | get(id:) | async throws → Instrument。不明ID・読込み・不正マスタを返す |
| GetScoreUseCase | execute(_:) | async throws → Score |
| GetInstrumentUseCase | execute(_:) | async throws → Instrument |
| CreatePerformanceTimelineUseCase | execute(_:) | throws → PerformanceTimeline（楽譜/楽器、変換不能ならエラー。運指未解決は正常な結果） |
| StartPlaybackUseCase | execute(_:) | async throws → PlaybackSession |
| PausePlaybackUseCase | execute(_:) | async throws → PlaybackSnapshot |
| StopPlaybackUseCase | execute(_:) | async throws → PlaybackSnapshot（停止後に音が残らない） |
| PlaybackService | start / pause / stop | 上記契約を実現、内部のSDK型を公開しない |
| PlaybackSession | initialSnapshot / events | 開始直後の初期状態、継続通知（AsyncStream等）。終了、失敗を明示。一時停止・停止・自然終了・異常終了時にストリーム終了 |

後続のUseCaseも公開操作はexecute(_:)に統一。Serviceの公開名は能力を表す。UseCaseは状態を保持しない。PlaybackSessionは戻り値の契約であって新たな管理クラスではない（値型候補）。外部境界エラーの詳細分類は実SDK調査後に定義。
Presenterは同一のセッションにつき1購読。1回の処理結果はasync/await、継続通知のみストリームとする。Coreの公開ストリームにSDK・Combine固有型を含めない。

## 7. 時間同期の実現方針（重要な技術判断候補）

- Score上のtickと基準秒、実際に経過する再生秒を区別する。速度変更後も基準秒のタイムラインは再生成しない。
- AudioPlaybackServiceが音声再生の予定時刻と実位置を一元管理する。音源と表示の時計を独立に進めない。
- Audio側は先行スケジュール等の適切な方式で発音・消音を処理し、Viewの描画フレーム・PresenterのTimerで音の開始を指示しない。
- Serviceは音声の時刻に対応するPlaybackSnapshotを通知。Viewは位置からノーツの画面座標を計算。判定ライン到達で開始時刻、後端通過で終了時刻となる。
- 表示の補間が必要なら同一時刻基準のみを使用。再生中断・シーク・速度変更の時点で補間を破棄する。
- 再生音色はAudioPlaybackService側で差替え可能。最初は独自の簡易合成音や利用許諾を確認したサンプルを用いる。AVAudioEngine/AVAudioUnitSamplerは技術候補、具体API・音源形式・配布ライセンスは検証前。
- 音源が対応できない音は警告と無音（提案）。SDK再生失敗は演奏エラーとして扱う。警告だけで将来の物理的発音可能性を断定しない。
- 同期の暫定受入条件: 仮に60fps相当の表示で、予定時刻に対する認識上のずれを計測する。ハードウェア出力遅延を含む定量的許容値は実機測定に基づき合意する。

## 8. Working SkeletonからUnit/Boltへ

初回は体験価値と技術リスクが大きいF01/F02をつなぐ。すべての要件の確定を待つ必要はない。

| Unit | 対象 | 成立条件・PBI |
|---|---|---|
| U01 | Working Skeleton | Assemblerから画面を生成し、固定楽譜+B♭トランペットJSONをロード。演奏タイムラインを実際に生成し、簡易音源と流れるノーツ、メーターが連動。停止・終了で無音。既存マスタを勝手に改変しない |
| U02 | 楽器マスタ対応 | 複数楽器の選択、操作機構に応じたレーン、移調、切替管、警告。実用運指の照合は別途必要 |
| U03 | MIDI楽曲取込み・保存 | PPQ、Note On/Off、絶対tick、テンポ・拍子、強弱を共通JSONへ正規化。エラー、取消、未対応データの扱いを検証 |
| U04 | 再生制御 | pause/stopの品質を固め、seek/rate等の合意範囲を追加。古いイベントと競合しない |
| U05 | 音源 | 権利確認済み音源、楽器別音色、端末実測、割込み対応 |
| U06 | 奏法 | ピッチ変化、音量・発音表現、原本の保持、音とメーター同期 |
| U07 | 簡易楽曲生成・手入力編集 | 最小データから共通JSON、編集・保存・再読込、入力保護、テンポ変更イベント |

Bolt = 上のUnit（又はその一部）を短い設計→実装→テスト→自己レビュー→確認のサイクルで進める。固定日数・クラス数へ機械的に対応させない。Mainに統合する際は結線・テスト・公開条件を確認する。共通Domain/Data変更は本線で一元管理する。

Skeleton暫定:
- 楽譜はオリジナルの短いサンプルJSON（休符、開放、単独/複数押下、テンポ変更を含む）。
- 音源は簡易音（正式音色ではない）。
- 初期選択はB♭トランペット。内蔵マスタの16楽器から選べる。外部楽曲の読込、速度変更、奏法、ゲームは後続の対象。
- 音声出力そのものをMockによる成功応答だけで成立としない。

## 9. テスト方針・受入トレーサビリティ

古典学派、Outside-inのPresenterTest（XCTest）と個別Entity/UseCaseテストを併用。UseCase Mockを新たに作らない。固定外部時計、AudioEngineWrapperのSpy/Fake、ファイル入力、Router Spyを用いて失敗も制御。

| 検証ID | 要件・Flow | 検証 |
|---|---|---|
| T01 | R01/F01 | 固定楽譜取得→演奏準備→ready。空曲・不正入力・ファイルエラー・取消で想定状態。 |
| T02 | R02/R07/F01 | 楽器JSON全件decode、ID一意、機構と操作定義整合、基音、実音・記譜音の変換。 |
| T03 | R07/R08 | 補正優先・替え指・理論候補・解決なし、開放と解決なしの区別、原Noteを保持。運指表と独立の実例で検証。 |
| T04 | R03 | 開放はレーンごと白、押下は対象レーンのみ青、休符は空白、警告ノーツが残る。 |
| T05 | R04 | 実音MIDI差に対応する無段階位置、半音・小数音程、単音曲や範囲端、休符での扱い。 |
| T06 | R05/F02 | 共通時点で音声イベントと表示状態を評価、自然終了・停止で無音。実端末の遅延測定は別途。 |
| T07 | R06/F03 | 一時停止/再開/シーク/変速後も曲位置整合。二重開始・古いイベント無効化・中断・エラー。 |
| T08 | R09 | 後続：原本不変、実際のピッチ曲線と音・メーターが一致。 |
| T09 | R13/F01 | notes順序、bpm等がtickを消費しないこと、休符時間、明示tick、長音途中のテンポ変更。サンプル絶対tick・秒を独立計算と比較。 |
| T10 | R10/F04 | Note On/Off、デルタタイムと絶対tick、PPQ、複数テンポ、Velocity0の終了、未対応イベント、不正MIDI。取消や失敗で保存しない。 |
| T11 | R11/F05 | 簡易入力の既定値、beats→tick、正規化エラー。共通JSONへ変換して同一のタイムライン生成を行う。 |
| T12 | R12/F05 | 作成・編集・保存・再読込結果の等価性、保存失敗で編集内容を維持、無断上書きなし。 |

テストは外部境界の変換・個別Entity/UseCase、要件Presenter、ScenePresenter、実画面と実SDKの結合確認へ積み上げる。Outside-inで上位の受入条件から定義してもよい。同期品質や音色の妥当性は実端末で確認する。実行結果は [実装・検証記録](ImplementationStatus.md) に記録する。

## 10. 未決事項・設計レビュー

次回の判断を優先する。以下は提案であって未承認の追加仕様ではない。

| ID | 確認事項 | 推奨初期案・影響 |
|---|---|---|
| Q01 | 初期楽曲の対象パート | MIDIを基本とすることは合意。SkeletonはサンプルJSON、1パート・単音。重音や複数パートの演奏範囲は保留。MusicXMLは後続候補。 |
| Q02 | 楽器切替と音名 | 実音は維持、表示は楽器ごとの記譜音。再生中は一時停止して再計算、続きから再開するかは要確認。編曲目的の移調は別操作。 |
| Q03 | メーターの表示範囲 | 曲ごとに固定の自動スケール。楽器別に固定する方法も候補。比較のしやすさが変わる。休符ではバー非表示を提案。 |
| Q04 | 理論運指と警告 | マスタ優先、未検証候補を区別、候補なしは警告、音源再生は可能なら行う。一致許容差・高音の注意・替え指の優先順位は要検討。 |
| Q05 | 楽器UI | 最初は3バルブ。4バルブ、切替レーン、トロンボーンの表示は別途試作で決定。 |
| Q06 | 音源・音声中断・OS | 標準SDK優先、配布許諾を確認。対象iOS/Swift/Xcodeと採用SDKを実装前に確認。バックグラウンドで停止、復帰時自動再開なしを提案。 |
| Q07 | 正式な再生制御 | 初回は再生・停止、一時停止まで。シーク・変速の操作と終了時位置は体験評価後に確定する。 |
| Q08 | 楽曲JSONの細部 | PPQ480・初期BPM120・Velocity80・拍子4/4・絶対tickの任意指定・先頭トラックに全曲テンポ等を置く案。ユーザーの演奏順記述要件を満たしたうえで確定。 |
| Q09 | MIDIの互換性 | PPQの標準MIDIを優先。原本の保持・書出し、途中program・pitch bend・control change、SMPTE・多声の扱いは未決。 |
| Q10 | 編集UIと保存 | ピアノロール案、保存先、楽曲名重複・上書き、未保存での離脱、再生中の変更反映は要確認。 |

### 自己レビュー

- Safety: 楽譜原本を保ち、運指なしと読込み失敗を区別。再生の停止・キャンセル・重複開始・古い通知を考慮。音源許諾・実機同期は未確認。
- Clarity: Epic×層、SceneState所有者、要件Presenterのreturn/throw、Serviceの時計所有、Assembler共有の明示。図と公開契約を照合した。
- Simplicity: Skeletonは1 Scene、楽曲機能追加時に選択・編集Sceneを増設。必要な要件Presenterだけ、手書きAssembler、App/Coreの2候補ターゲット。Interactor/Container/Manager/Game専用構造は先行しない。
- 既存影響: 参照ZIPは編集せず、既存Xcodeプロジェクトはこの作業領域に未提供。ディレクトリ・契約は新規設計案。運指マスタの形式を維持。
- 実施済み検証: 既存16 JSONのパース、schemaVersionとファイル名/ID照合、144補正運指の公称半音差・倍音近似と指定Pitchの一致（全件数式上の一致）。これは実楽器の運指表との照合や実奏可能性の保証ではない。
- 0.2で追加した検証: 本書の5つのJSON例をパース。独立した簡易計算でサンプルの開始tick、強弱の継承、曲長（3.928571秒）、長音途中のテンポ変更（0〜1.5秒、1.5〜2.5秒）を照合。これはSwiftの実装やMIDIファイル解析の検証ではない。
- 実装の検証結果は [実装・検証記録](ImplementationStatus.md) を参照。設計のレビューと承認は別途行う。
- 変更履歴: 0.2 Draft（2027-01-02）: MIDIベースのScore JSON、notes内のテンポ等の順次記述、MIDI取込・簡易生成・手入力編集、データ正規化・絶対tick・テンポ区間変換の提案をR10–R13/U03/U07/T09–T12へ反映。従来のR01–R09、楽器マスタ・時計同期・ゲーム保留を維持。
- 参照箇所: Overview 0.14、Architecture Rules §1–7、Placement §3–6、Development Process §2.3/3.1/4/4.2/7.5/8、AI Implementation §1.1–1.3/3–5.3/5.5–5.6、Testing §2–4、CodingのInput命名・状態・非同期方針。各文書の推奨、研究案、必須を区別した。
