# BrassSimulator デモモードのシーケンス図

Working Skeleton 0.1.0 の処理順序とモジュール間のやり取りを示す。責務・結線と日本語の処理定義は [デモモード詳細設計](Demo_LogicDesign.md) を参照。

<a id="f01"></a>
## F01 演奏準備と楽器切替

[日本語の処理定義](Demo_LogicDesign.md#f01)

```mermaid
sequenceDiagram
    participant V as DemoView
    participant P as DemoPresenter
    participant I as List/Get Instrument UseCase
    participant S as GetScoreUseCase
    participant R as Bundleの楽器・楽譜Repository
    participant T as CreatePerformanceTimelineUseCase
    alt タイムラインがない画面表示
        V->>P: viewDidAppear()
    else 別の楽器を選択
        V->>P: selectedInstrument(id)
        P->>P: 停止処理 F03 と楽器IDの更新
    else 準備失敗後の再試行
        V->>P: tappedRetry()
    end
    P->>P: 以前の準備を取り消す
    P-->>V: 読み込み中
    alt 現在の準備が成功
        P->>I: 楽器一覧を取得して完了を待つ
        I->>R: 楽器一覧を読み込む
        R-->>I: 楽器一覧
        I-->>P: 楽器一覧
        P->>S: 内蔵の練習楽譜を取得して完了を待つ
        S->>R: 楽譜を読み込む
        R-->>S: Score
        S-->>P: Score
        P->>I: 選択楽器を取得して完了を待つ
        I->>R: 選択楽器を読み込む
        R-->>I: Instrument
        I-->>P: Instrument
        P->>T: execute(score, instrument)
        T-->>P: PerformanceTimeline
        P-->>V: 選択楽器のタイムラインと先頭位置
    else 現在の準備で取得または生成が失敗
        Note over P,T: 各呼び出しの失敗時点で後続の取得・生成を中断する
        P-->>V: エラーと再試行
    else 準備の取り消しまたは切替
        Note over P,R: 各取得の完了時に取消を確認し、残りの取得・生成を中断する
        Note over P: 古い結果は反映しない。現在の準備の取消はエラー表示せず終了する
    end
    Note over P: 現在の準備が終了した時点でタスクを解放する
```

<a id="f02"></a>
## F02 再生と表示の同期

[日本語の処理定義](Demo_LogicDesign.md#f02)

```mermaid
sequenceDiagram
    participant V as DemoView
    participant P as DemoPresenter
    participant U as StartPlaybackUseCase
    participant S as AudioPlaybackService
    participant A as AVFoundation
    V->>P: tappedPlay()
    P->>U: execute(timeline, startPosition)
    U->>S: start(timeline, startPosition)
    S->>S: 以前の再生を停止
    alt 開始成功
        S->>S: 再生範囲を検証し、残りの音声を生成
        S->>A: 音声出力を開始
        S-->>U: PlaybackSession
        U-->>P: PlaybackSession
        P-->>V: 開始位置と再生状態
        loop 停止や終了まで
            S->>A: 音声プレーヤーの位置を取得
            S-->>P: PlaybackSnapshot を継続通知
            P-->>V: 位置・状態・エラーをまとめて反映
            V->>V: 同じ位置で運指とメーターを描画
        end
        alt 自然終了または音声エンジン停止を検知
            S->>S: 最終通知とストリーム終了
            S->>A: 音声出力を停止
            S-->>P: 終了または失敗の状態を購読側で受信
            P-->>V: 曲の末尾または中断位置とエラー
            Note over P: 通知終了時に今回の購読タスクを解放する
        else 一時停止または停止の操作
            Note over V,S: F03 の停止制御に従う
        end
    else 開始失敗
        Note over S,A: 入力エラー、音声生成エラー、または音声出力の開始エラー
        S-->>U: エラー
        U-->>P: エラー
        P-->>V: 失敗状態とエラー表示
    end
```

<a id="f03"></a>
## F03 一時停止・再開・停止

[日本語の処理定義](Demo_LogicDesign.md#f03)

```mermaid
sequenceDiagram
    participant V as DemoView
    participant P as DemoPresenter
    participant U as Pause/StopPlaybackUseCase
    participant S as AudioPlaybackService
    participant A as AVFoundation
    alt 一時停止または非アクティブ化
        V->>P: tappedPause() または interrupted()
        Note over P: 再生中の場合に実行する
        P->>P: 現在の購読を取り消す
        P->>U: 一時停止を要求
        U->>S: pause()
        S->>A: 音声時計から位置を取得
        A-->>S: 確定位置の算出に使う値
        S->>S: 一時停止状態で終了処理
    else 停止、楽器切替、または画面終了
        V->>P: 停止操作または画面イベント
        P->>P: 現在の購読を取り消す
        P->>U: 停止を要求
        U->>S: stop()
        S->>S: 先頭位置と停止状態で終了処理
    end
    S->>A: 音声出力を停止
    S-->>U: 停止処理後の PlaybackSnapshot
    U-->>P: 確定した位置と状態
    P-->>V: 確定位置を反映
    opt 一時停止後に再生を押す
        V->>P: tappedPlay()
        Note over P,S: 保持位置を指定して F02 の再生を開始する
    end
```
