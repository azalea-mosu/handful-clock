# 手のかかる時計 (handful-clock)

**わざと狂う時計**の iPhone アプリです。ゼンマイがほどけたり電池が弱ったりすると、機械としての限界から正しい時刻が少しずつずれていきます。人が面倒を見て(巻き上げる、電池を替える、時刻を合わせる)付き合っていく時計です。

時計は3種類あり、どれを表示していても裏で同時に狂い続けます。アプリを閉じている間も止まりません(開いたときに経過時間をまとめて計算します)。

| 時計 | 動力 | 主なずれの原因 | 人の手入れ |
|---|---|---|---|
| 手巻き | ゼンマイ(42時間で止まる) | ほどけるにつれて振り角が落ち、急に遅れる(等時性の崩れ)。温度、姿勢差、個体差 | 竜頭を巻く、緩急針、時刻合わせ |
| 自動巻き | ゼンマイ + **iPhone の歩数計** | 手巻きと同じ。腕に着けている間はケースが体温で温まる | 歩く(歩くとローターが回って巻かれる)、竜頭、時刻合わせ |
| クオーツ | 電池 | 水晶の温度特性(25℃を頂点に遅れる)。電圧が下がると2秒運針になり、さらに下がるとモーターが運針を取りこぼして遅れ、止まる | 電池交換(外している間は止まる)、トリマー、時刻合わせ |

室温は季節で変わります(夏は平均25℃前後、冬は9℃前後。その上に1日の寒暖差が重なる)。機械式は冷えると進み、クオーツは25℃から離れるほど遅れるので、一度緩急針やトリマーを合わせても、季節が変われば再び調整が必要になります。季節は北半球を想定しています(`Calibration.warmestDayOfYear`)。

新品のクオーツに入っているのは寿命の短い「モニター電池」なので、早めに電池切れになります。

## 操作

- **竜頭**(文字盤の右。タイマーアプリのピッカーのように上下が薄れて見える円筒): タップで引く/押す。上へドラッグで巻く。引いた状態でドラッグすると針が回る
- 竜頭を引くと**秒針が止まる**(ハック機能)。正しい時刻の0秒で押し込めばぴったり合わせられる
- 竜頭を引いている間は、文字盤をなぞっても分針を回せる
- 巻くときと針を回すときは、カチカチという振動が返ってくる
- **答え合わせ**: 青い細い針が正しい時刻。オフにすると自分の感覚と他の時計だけが頼り
- **ずれの誇張**: ×1(実機並み、1日に数秒)/ ×10 / ×100

## ウィジェット

ホーム画面(小・中)とロック画面(円形・長方形・1行)に置けます。長押しの「ウィジェットを編集」で、表示する時計(アプリで表示中 / 手巻き / 自動巻き / クオーツ)を選べます。

- 針の絵は1分ごとに描き変わります(ウィジェットは毎秒は描き直せないため、秒針はありません)
- デジタル表示(中・長方形・1行)は秒まで動きます
- 「誰も触らなかった場合」の2時間先までを前もって計算しています。歩いて自動巻きが巻かれた分は、アプリを開いたときに反映されます
- 止まった時計には警告マークが付きます。タップするとその時計の画面が開きます

アプリとウィジェットは App Group(`group.<prefix>.handfulclock`)で状態ファイルを共有しています。`<prefix>` はビルド設定 `BUNDLE_ID_PREFIX` で決まります。

## 構成

```
HandfulClockCore/   ずれの計算部分(画面に依存しない Swift パッケージ。Linux でもテストできる)
  Calibration.swift   狂い方を決める定数(ここをいじると味付けが変わる)
  Physics.swift       振り角・等時性、放電曲線、取りこぼし確率、室温(季節と1日の変化)
  Watch.swift         時計の状態、シミュレーション、人の操作、記録
Shared/             アプリとウィジェットで共用(文字盤の絵、保存、表記)
Widget/             ウィジェット(WidgetKit)
App/                iOS アプリ(SwiftUI)
  ClockStore.swift    状態の保持・保存、毎フレームの更新、歩数計の取り込み
  PedometerService.swift  CoreMotion。閉じていた間の歩数も1時間ごとに後から取り込む
  WatchFaceView.swift 文字盤(Canvas)と竜頭のジェスチャー
  ContentView.swift   状態・手入れ・歩度の内訳・設定・記録
  Haptics.swift       竜頭の手応え
project.yml         XcodeGen の設定
```

## 動かし方(Mac)

```sh
brew install xcodegen
xcodegen                 # HandfulClock.xcodeproj を生成
open HandfulClock.xcodeproj
```

シミュレーターでも動きますが、歩数計(自動巻き)と振動は実機でしか確かめられません。実機で動かすときは `project.yml` の `DEVELOPMENT_TEAM` と `BUNDLE_ID_PREFIX` を自分のものにしてください。

## iPhone に入れる(TestFlight、Mac 不要)

GitHub Actions で署名して App Store Connect にアップロードし、iPhone の TestFlight アプリから入れます。Apple Developer Program(年 99 ドル)が必要です。

### 1. Apple 側の準備(最初の1回だけ)

1. [Apple Developer Program](https://developer.apple.com/programs/) に登録する
2. 逆ドメインのプレフィックスを決める(例: `com.yourname`)。以下 `<prefix>` と書く
3. [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list) で登録する
   - App Groups: `group.<prefix>.handfulclock`
   - App ID: `<prefix>.handfulclock`(Capabilities で App Groups をオンにし、上のグループを選ぶ)
   - App ID: `<prefix>.handfulclock.widget`(同じく App Groups をオンにして同じグループを選ぶ)
4. [App Store Connect](https://appstoreconnect.apple.com/) の「アプリ」→「+」→「新規 App」で、バンドル ID `<prefix>.handfulclock` のアプリを作る(名前は「手のかかる時計」など。SKU は何でもよい)
5. App Store Connect の「ユーザとアクセス」→「統合」→「App Store Connect API」で、アクセス権「Admin」のキーを作る。Key ID・Issuer ID を控え、`.p8` ファイルをダウンロードする(ダウンロードは1回しかできない)
6. [Membership](https://developer.apple.com/account) ページで Team ID を控える

### 2. GitHub 側の設定

リポジトリの Settings → Secrets and variables → Actions で登録する。

| 種類 | 名前 | 値 |
|---|---|---|
| Secret | `APPLE_TEAM_ID` | Team ID |
| Secret | `ASC_KEY_ID` | Key ID |
| Secret | `ASC_ISSUER_ID` | Issuer ID |
| Secret | `ASC_KEY_P8` | `.p8` ファイルの中身をそのまま貼る(`-----BEGIN PRIVATE KEY-----` から最後の行まで) |
| Variable | `BUNDLE_ID_PREFIX` | `<prefix>`(例: `com.yourname`) |

### 3. アップロードしてインストール

1. Actions タブ →「TestFlight」→「Run workflow」
2. 成功したら 10〜30 分ほどで App Store Connect の TestFlight にビルドが現れる
3. App Store Connect の TestFlight →「内部テスト」でグループを作り、自分を追加する
4. iPhone に TestFlight アプリを入れ、届いた招待から「手のかかる時計」をインストールする

2回目以降は「Run workflow」を押すだけで、新しいビルドが TestFlight に届きます(TestFlight のビルドは 90 日で期限切れ)。

## テスト(計算部分)

```sh
cd HandfulClockCore && swift test
```

## これからやりたいこと

- 時報(ピッ、ピッ、ピッ、ポーン)を鳴らして耳で合わせる
- ずれの履歴グラフ(`Watch.history` に記録済み)
- 「ゼンマイが切れそう」「電池が弱っている」の通知
- Apple Watch 版(本物のデジタルクラウンで巻く)
