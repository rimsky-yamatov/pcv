# PC-V

PC-98 風の 64bit OS。カーネルは **V 言語**、BASIC は **x86-64 機械語に直接コンパイル**し、
実行ファイルは **ELF64 (`.ELF`)** として保存・実行します。

- 実機(レガシー BIOS)で起動: MBR → stage2 → long mode → V カーネル
- 永続ファイル: FAT16 (8.3 名、サブディレクトリ、BIOS INT 13h 経由で HDD/USB/SATA に対応)
- 割り込み: IDT、PIC、100Hz タイマ、PS/2 キーボード・マウス
- BASIC 標準搭載(起動すると BASIC の `Ok` プロンプト)、GUI デスクトップあり

## ビルドと実行

必要: `v`(V コンパイラ)、`gcc`(-m64)、`nasm`、`ld`、`python3`、`mtools`、`dosfstools`、`qemu-system-x86_64`

    make            # build/pcv.img (16 MiB ディスクイメージ) を作る
    make run        # QEMU で起動
    sudo dd if=build/pcv.img of=/dev/sdX bs=1M conv=fsync   # USB メモリ/HDD に書き込み (実機用)

`rootfs/` の中身がディスク(FAT16)に入ります。実機では**レガシー BIOS(CSM)ブート**が必要です。

## ディスク構成

| LBA | 内容 |
|-----|------|
| 0 | MBR + パーティションテーブル |
| 1-32 | stage2 ローダ |
| 64- | カーネル (最大 896 セクタ、メモリ上は 0x10000-0x9F000 に収まること) |
| 2048- | FAT16 データ領域 (パーティション 1) |

## BASIC (PC-V BASIC)

行番号付きプログラム + ダイレクトモード。`RUN` すると全体を **x86-64 機械語にコンパイル**し、
ELF として読み込んで実行します(VM ではありません)。

コマンド: `RUN ["file"]` `LIST [a[-b]]` `NEW` `LOAD "f"` `SAVE "f"` `FILES` `KILL` `NAME a AS b`
`CHDIR` `MKDIR` `COMPILE "NAME"`(→ `NAME.ELF`) `GUI` `SYSTEM`(再起動)。`NAME.ELF` と入力するとその ELF を実行。
起動時に `AUTOEXEC.ELF` / `AUTOEXEC.BAS` があれば自動実行します。

文: `LET PRINT INPUT LINE INPUT IF/THEN/ELSE FOR/NEXT WHILE/WEND GOTO GOSUB/RETURN ON..GOTO/GOSUB
DIM DATA/READ/RESTORE DEF FN SWAP END STOP CLS LOCATE COLOR PSET PRESET LINE(B/BF) CIRCLE PAINT
BEEP SOUND DELAY RANDOMIZE OPEN/CLOSE (INPUT/OUTPUT/APPEND, PRINT#, INPUT#, LINE INPUT#) OUT CALL`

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
| `INP(p)` `OUT p,v` | I/O ポート |
| `CALL addr` | 機械語ルーチンの呼び出し |

物理アドレスへの書き込みに保護はありません(OS 自身も壊せます)。

### 生成されるコード

- 数値は xmm0、文字列は rax(ポインタ)に置く単純なアキュムレータ方式。`+ - * /`、比較、`FOR/NEXT`、`GOTO/GOSUB`、
  `PEEK/POKE/INP/OUT/SQR` は機械語としてインライン展開。複雑な処理はテーブル経由でカーネルのランタイム(V 製)を呼びます。
- ELF は静的 ELF64 (ET_EXEC, PT_LOAD 1 個, vaddr 0x400000)。ランタイム関数テーブルは 0x300000 固定。

## GUI (`GUI` コマンド / デスクトップのアイコン)

ウィンドウ、タスクバー、スタートメニュー、マウスカーソル。アプリ: Notepad (Ctrl+S 保存, F5 で .BAS 実行)、
Files (開く/フォルダ作成/削除/名前変更, .ELF は全画面実行)、Paint (BMP 保存/読み込み)、Calculator、Clock、System Info。
`BASIC` アイコン / メニューで BASIC コンソールに戻ります。

## 構成

    boot/    mbr.asm stage2.asm (A20, E820, VBE 640x480, long mode, BIOS thunk)
    kernel/  entry/cpu/isr/libc/x87/elfrun .asm と *.v
             gfx console kbd mouse disk fat* fsapi elf  : OS 本体
             bas_*.v x64asm.v rtlib.v                   : BASIC コンパイラとランタイム
             gui_core.v gui_apps.v                      : デスクトップ
    tools/   mkimage.sh runbas.sh typekeys.py guitest.py shot.sh
    tests/   bas/*.bas (機能テスト)  hello.asm (手書き ELF)
    rootfs/  ディスクに入るファイル (サンプル BASIC など)

## 制限・未確認事項

- 実機では未検証です(QEMU/SeaBIOS でのみ確認)。ディスクアクセスは BIOS INT 13h 経由のため、PIC 割り込みを BIOS 呼び出し中は
  すべてマスクしています。USB の BIOS 実装によってはタイマ割り込みが必要で動かない可能性があります。
- 表示は VGA ROM フォントのため日本語(漢字・かな)は表示できません。キーボードは US 配列を想定。
- 文字列のガベージ処理は簡易的(一時領域は文は単位で解放、変数は所有コピー)。
- `PRINT USING`、`ON ERROR`、`CIRCLE` の弧/楕円、`VIEW` などは未実装です。
