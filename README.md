# PC-V

PC-98 風の 64bit OS。カーネルは **V 言語**、BASIC は **x86-64 機械語に直接コンパイル**し、
実行ファイルは **ELF64 (`.ELF`)** として保存・実行します。

- 実機(レガシー BIOS)で起動: MBR → stage2 → long mode → V カーネル
- 永続ファイル: FAT16 (8.3 名、サブディレクトリ、BIOS INT 13h 経由で HDD/USB/SATA に対応)
- 割り込み: IDT、PIC、100Hz タイマ、PS/2 キーボード・マウス
- BASIC 標準搭載(起動すると BASIC の `Ok` プロンプト)、GUI デスクトップあり
- ISO (CD) 起動 + 書き込み可能な永続データディスク (→ [PERSISTENT.md](PERSISTENT.md))
- テストはすべて C 製 (`make test`)、GitHub Actions で自動ビルド、タグ push でリリース

## ビルドと実行

必要: `v`(V コンパイラ。固定バージョンは `.v-version`)、`gcc`、`nasm`、`ld`、`mtools`、`dosfstools`、`xorriso`、`qemu-system-x86_64`
(Debian/Ubuntu なら `tools/ci-setup.sh` で依存パッケージと V をまとめて用意できます)

    make              # build/pcv.img (16 MiB の起動ディスクイメージ)
    make iso          # build/pcv.iso (起動 ISO)
    make data         # build/pcvdata.img (空の永続データディスク, DATA_MIB=64)
    make run          # QEMU で起動
    make run-iso      # ISO + データディスクで起動
    make test         # C 製テストスイート (BASIC 出力, GUI スモーク, 永続ディスク)
    make dist         # リリース用成果物を dist/ に作る
    sudo dd if=build/pcv.img of=/dev/sdX bs=1M conv=fsync   # USB メモリ/HDD に書き込み (実機用)

`rootfs/` の中身がディスク(FAT16)に入ります (`/HOME` `/DOCS` `/SAMPLES`。例: `LOAD "SAMPLES/DEMO.BAS"`)。実機では**レガシー BIOS(CSM)ブート**が必要です。

## テストと CI

テストランナーも補助ツール (`tools/mkimage.c`, `tools/ppm2png.c`, `tests/qtest.c`) もすべて C で、Python 等は不要です。

- `qtest suite`: `tests/bas/*.bas` を AUTOEXEC として起動し、シリアル出力を `*.out` と比較
- `qtest samples`: すべてのサンプルを名前で起動し、エラーが出ないか確認
- `qtest gui`: GUI (`/SYSTEM/GUI.ELF`) を起動し、QEMU モニタでマウス/キーを送って画素値を検証
- `qtest persist`: データディスク接続で書き込み → 再起動 → 読み戻し (起動ディスク/ISO の両方)
- `qtest record`: 新しいテストの期待値を記録 (出力は必ず目で確認してからコミットすること)
- `qtest shot`: 画面を PPM で保存 (`build/tools/ppm2png` で PNG に変換)

GitHub Actions: `.github/workflows/ci.yml` が push / PR ごとにビルドとテストを実行し、
`.github/workflows/release.yml` が **`v*` タグの push** でビルド・テストし、
ISO・ディスクイメージ・永続データディスク (raw/qcow2/vhd/vmdk)・`mkimage`・起動スクリプト・SHA256SUMS を GitHub Release に添付します。

    git tag v0.2.0 && git push origin v0.2.0

## ディスク構成

| LBA | 内容 |
|-----|------|
| 0 | MBR + パーティションテーブル |
| 1-32 | stage2 ローダ |
| 64-2047 | カーネル (最大 1984 セクタ)。stage2 が INT 15h/87h でメモリ 1 MiB 以降 (0x100000-0x1F0000) にコピーして起動 |
| 2048- | FAT16 データ領域 (パーティション 1) |

## BASIC (PC-V BASIC)

**テトリス**: `RUN "SAMPLES/TETRIS.BAS"` (←→ 移動, ↑ 回転, ↓ 落下, Space 一気に落とす, P 一時停止, Q 終了)

**名前だけで起動**: コンソールやターミナルで `CHESS` `SNAKE` `TETRIS` のように入力できます
(現在のフォルダか `/SAMPLES` の .BAS/.ELF。`RUN "ファイル"` と同じく、メモリ上のプログラムは置き換わります)。

**アイコン画像**: デスクトップのアイコンを右クリックして BMP のパスを入力します(空欄で既定に戻る)。
ターミナルでは `icon chess /home/my.bmp` / `icon chess reset`。どの大きさの 24/32bit BMP でも 32x32 に縮小し、
マゼンタ (FF00FF) は透明になります。Paint で描いて Save した画像も使えます。

**チェス** (BASIC 製, マウス操作): `CHESS` またはデスクトップの Chess アイコン。CPU 対戦(先手/後手)と 2 人対戦。
**サンプル (BASIC 製。名前だけで起動できます)**

| 名前 | 内容 |
|---|---|
| `CUBE` | 回転する 3D 図形 (1-5: 立方体/四角錐/正八面体/トーラス/4 次元超立方体, ドラッグで回転, ←→ 速度, Space 停止) |
| `TICTAC` | マウスで遊ぶ○×ゲーム (CPU は無敗, 2 人対戦あり) |
| `LIFE` | ライフゲーム (マウスで描画, G: グライダー銃, R/C/Space/+-) |
| `MANDEL` | マンデルブロ集合 (クリックで拡大, 右クリックで縮小, D: 自動ズーム) |
| `STARS` | ワープする星空 (↑↓ 速度, マウスで操舵, Space: ハイパースペース) |
| `PONG` | ポン (1: CPU 対戦, 2: 2 人, D: デモ。W/S と ↑↓) |
| `BREAKOUT` | ブロック崩し (マウス/←→, Space 発射, A: 自動プレイ) |
| `MAZE` | 迷路の生成と探索 (幅優先/深さ優先) |
| `SORT` | ソートの可視化 (バブル/挿入/選択/シェル/クイック) |
| `SPIRO` | スピログラフ |

名前は 8.3 形式 (8 文字以内) です。

**フライトシミュレーター**: `FLIGHT` (3D ワイヤーフレーム)。→/← 右/左にバンク, ↑ 機首下げ(降下), ↓ 機首上げ(上昇),
A/Z スロットル, P 一時停止, R やり直し, Q 終了。バンクで旋回し、上昇すると減速、遅すぎると失速します。
BASIC には `KEYDOWN(n)` があります (キーを押している間 1。矢印は 上200 左203 右205 下208, A=30, Z=44)。

**スネーク**: `RUN "SAMPLES/SNAKE.BAS"` (矢印で移動, R 再開, Q 終了)

BASIC には `MOUSE(n)` があります (0: X, 1: Y, 2: 押下中のボタン, 3: 前回から押されたボタン)。

**スクリーンエディタ** (N88-BASIC 風): 矢印キーで画面のどこへでも移動し、Enter でカーソルのある行を入力します。
`LIST` した行を直接書き換えられます。既定は上書き、`INS` で挿入に切り替え。`Home`/`End` 行頭/行末、
`ESC` 行消去、`Ctrl+L` 画面消去。行番号付きの行を入力したときは `Ok` を表示しません。

行番号付きプログラム + ダイレクトモード。`RUN` すると全体を **x86-64 機械語にコンパイル**し、
ELF として読み込んで実行します(VM ではありません)。

コマンド: `RUN ["file"]` `LIST [a[-b]]` `NEW` `LOAD "f"` `SAVE "f"` `FILES` `KILL` `NAME a AS b`
`CHDIR` `MKDIR` `COMPILE "NAME"`(→ `NAME.ELF`) `GUI` `SYSTEM`(再起動)。`NAME.ELF` と入力するとその ELF を実行。
起動時に `AUTOEXEC.ELF` / `AUTOEXEC.BAS` があれば自動実行します。

文: `LET CONST PRINT PRINT USING WRITE INPUT LINE INPUT`、制御: `IF/THEN/ELSE` (1 行) と
`IF..THEN` / `ELSEIF` / `ELSE` / `END IF` (ブロック)、`SELECT CASE` (`CASE a, b TO c, IS >= n`, `CASE ELSE`, 文字列可)、
`FOR/NEXT` `WHILE/WEND` `DO/LOOP [WHILE|UNTIL]` `EXIT FOR|DO|WHILE` `GOTO GOSUB/RETURN ON..GOTO/GOSUB`、
エラー処理: `ON ERROR GOTO n` `RESUME [NEXT|n]` `ERROR n` と関数 `ERR` `ERL`、
データ: `DIM ERASE DATA/READ/RESTORE DEF FN SWAP MID$(a$,s,n)=b$`、
画面: `CLS LOCATE COLOR PSET PRESET LINE(B/BF) CIRCLE(弧・楕円) PAINT GET PUT(PSET/PRESET/XOR/OR/AND)`、
音: `BEEP SOUND PLAY`(音楽マクロ言語: `CDEFGAB # + - O L T R < > .`)、`DELAY`(ms) `SLEEP`(秒)、
ファイル: `OPEN/CLOSE`(INPUT/OUTPUT/APPEND, `PRINT#` `INPUT#` `LINE INPUT#` `WRITE#`) `BLOAD/BSAVE`(DEF SEG 相対) `BLOADP/BSAVEP`(物理アドレス)
`KILL NAME CHDIR MKDIR RMDIR FILES MOUNT`、その他 `OUT CALL RANDOMIZE END STOP`

関数: `ABS INT FIX SGN SQR SIN COS TAN ATN EXP LOG RND LEN ASC VAL INSTR CHR$ LEFT$ RIGHT$ MID$ STR$
HEX$ OCT$ BIN$ STRING$ SPACE$ UCASE$ LCASE$ LTRIM$ RTRIM$ INKEY$ INPUT$ TIMER DATE$ TIME$ POINT EOF LOF
POS CSRLIN FRE CINT INP` と `FN名`。数値は倍精度、`%` 変数は整数に丸め、`$` は文字列。

### PEEK / POKE

| | |
|---|---|
| `DEF SEG = s` | セグメント設定 (`PEEK`/`POKE`/`PEEKW`/`POKEW` のアドレスは `s*16 + offset`) |
| `PEEK(a)` `POKE a,v` | 1 バイト (DEF SEG 相対) |
| `PEEKW(a)` `POKEW a,v` | 2 バイト (DEF SEG 相対) |
| `PEEKP(a)` `POKEP a,v` | 1 バイト (物理アドレス) |
| `PEEKPW` `POKEPW` / `PEEKPD` `POKEPD` | 2 / 4 バイト (物理アドレス) |
| `VARPTR(var)` | 変数スロットの物理アドレス (`PEEKP`/`POKEP` で中身を直接触れる) |
| `INP(p)` `OUT p,v` | I/O ポート |
| `CALL addr` | 機械語ルーチンの呼び出し |

物理アドレスへの書き込みに保護はありません(OS 自身も壊せます)。

### 生成されるコード

- 数値は xmm0、文字列は rax(ポインタ)に置く単純なアキュムレータ方式。`+ - * /`、比較、`FOR/NEXT`、`GOTO/GOSUB`、
  `PEEK/POKE/INP/OUT/SQR` は機械語としてインライン展開。複雑な処理はテーブル経由でカーネルのランタイム(V 製)を呼びます。
- ELF は静的 ELF64 (ET_EXEC, PT_LOAD 1 個, vaddr 0x400000)。ランタイム関数テーブルは 0x300000 固定。

## GUI (`GUI` コマンド / デスクトップのアイコン)

ウィンドウ、タスクバー、スタートメニュー、マウスカーソル。アプリ: Notepad (Ctrl+S 保存, F5 で .BAS 実行)、
Files (開く/フォルダ・ファイル作成/コピー/切り取り/貼り付け/削除/名前変更, .ELF は全画面実行),
Terminal (`help` でコマンド一覧: ls cd pwd cat mkdir rmdir touch rm cp mv echo edit run など、Tab 補完)、Paint (BMP 保存/読み込み)、Calculator、Clock、System Info。
`BASIC` アイコン / メニューで BASIC コンソールに戻ります。

デスクトップはカーネルの一部ではなく、**独立した ELF (`/SYSTEM/GUI.ELF`, ソースは `gui/`)** です。`GUI` コマンドで
カーネルがそれを 0xA00000 以降に読み込んで実行し、終了するとコンソールに戻ります。デスクトップからプログラム
(BASIC / ELF) を起動するときは、カーネルがそのプログラムをユーザ領域 (0x400000-0xA00000) に読み込んで実行し、戻ってきます
(`kelf_run` は入れ子にできます)。

### カーネルサービス (デスクトップとの境界)

デスクトップがカーネルとやりとりするのは、固定アドレス 0x2F8000 の**関数ポインタ表**だけです。引数と戻り値は整数とポインタだけで
(文字列は ポインタ+長さ)、ABI は C そのものです。定義は `kernel/svc.v` で、描画、マウス/キーボード、ファイル、時計、プログラム起動、
メモリ確保などを提供します。呼び出し側のスタブ (`svc_<名前>`) は `kernel/svc.v` の `//svc 名前` の並びから Makefile が
`build/svc.inc` として自動生成するので、表とスタブの順序はずれません。**新しいサービスは `svc_init` の末尾に追加**します
(デスクトップは起動時に、カーネルのサービス数が自分の想定以上かを確認します)。

## 構成

    boot/    mbr.asm stage2.asm (A20, E820, VBE 640x480, long mode, BIOS thunk)
    kernel/  entry/cpu/isr/libc/x87/elfrun .asm と *.v
             gfx console kbd mouse disk fat* fsapi elf  : OS 本体
             bas_*.v x64asm.v rtlib.v                   : BASIC コンパイラとランタイム
             svc.v cursor.v                              : デスクトップ向けサービス表、マウスカーソル描画
    gui/     デスクトップ (V 製の独立 ELF: build/gui.elf → /SYSTEM/GUI.ELF)
             svc.v      : カーネルサービスの薄いラッパー (これ以外にカーネルのコードは使わない)
             gui_*.v icons.v fsutil.v : ウィンドウ、アプリ、アイコン、ファイル操作
             entry.asm libc.asm gui.ld : 入口とスタブ、確保/終了のフック、リンカスクリプト
    tools/   mkimage.c ppm2png.c ci-setup.sh run-qemu.sh/.bat   (ホスト用ツール、すべて C かシェル)
    tests/   qtest.c (C 製テストランナー)  bas/*.bas + *.out (期待出力)  hello.asm (手書き ELF)
    .github/ workflows/ci.yml release.yml
    rootfs/  ディスクに入るファイル (サンプル BASIC など)

## 制限・未確認事項

- 実機では未検証です(QEMU/SeaBIOS でのみ確認)。ディスクアクセスは BIOS INT 13h 経由のため、PIC 割り込みを BIOS 呼び出し中は
  すべてマスクしています。USB の BIOS 実装によってはタイマ割り込みが必要で動かない可能性があります。
- 表示は VGA ROM フォントのため日本語(漢字・かな)は表示できません。キーボードは US 配列を想定。
- 文字列のガベージ処理は簡易的(一時領域は文は単位で解放、変数は所有コピー)。
- `VIEW`、`SUB/FUNCTION`、`PRINT USING` の指数書式 (`^^^^`) などは未実装です。
- GitHub Actions のワークフローはローカルでは実行できないため、ビルド手順 (`tools/ci-setup.sh`, `make test`, `make dist`) のみ手元で検証しています。
