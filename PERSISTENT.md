# 永続ディスク (Persistent data disk)

PC-V のファイルは FAT16 ボリュームに保存されます。**ISO (CD) は読み取り専用**なので、ISO から起動するときは
書き込み可能な「データディスク」を 2 台目のドライブとして接続します。PC-V は起動時にドライブ 80h〜8Fh を走査し、
ボリュームラベルが **`PCVDATA`** のディスクを自動的に書き込み可能なドライブとしてマウントします
(見つからなければ起動ディスクを使います)。起動バナーにマウント状況が表示されます。

    PC-V v0.2.0  BASIC (native x86-64 compiler)
    Volume PCVDATA on drive 81h (writable)

## リリースに入っているもの

| ファイル | 用途 |
|---|---|
| `pcv-<ver>.iso` | 起動 ISO (El Torito, ハードディスクエミュレーション)。CD/DVD、仮想マシン、USB (ISO ハイブリッドではない点に注意) |
| `pcv-<ver>.img.gz` | 起動ディスクイメージ (16 MiB, 書き込み可)。`dd` で USB メモリ/HDD に書き込むとそのまま永続ディスクになる |
| `pcv-data-64MiB.img.gz` | 空の永続データディスク (ラベル PCVDATA)。raw |
| `pcv-data-64MiB.qcow2` / `.vhd` / `.vmdk` | 同じデータディスクを QEMU / Hyper-V・VirtualBox / VMware 形式に変換したもの |
| `mkimage-linux-x86_64` | 任意サイズ (10〜2000 MiB) のデータディスクを作るツール |
| `run-qemu.sh` / `run-qemu.bat` | ISO + データディスクで QEMU を起動するスクリプト |
| `SHA256SUMS` | チェックサム |

## 使い方

### QEMU

    gunzip -k pcv-data-64MiB.img.gz
    qemu-system-x86_64 -m 128 -cdrom pcv-<ver>.iso -boot d \
        -drive file=pcv-data-64MiB.img,format=raw,if=ide,index=1

(または `./run-qemu.sh pcv-<ver>.iso pcv-data-64MiB.img`)

### VirtualBox / VMware / Hyper-V

1. 新規 VM: Type=Other、64bit、メモリ 128 MiB 以上、**レガシー BIOS (EFI は無効)**。
2. IDE の光学ドライブに ISO を、IDE の 2 台目ハードディスクに `.vmdk` / `.vhd` を接続。
3. 起動すると `Volume PCVDATA on drive 81h (writable)` と表示されれば OK。

### 実機 (USB メモリ)

- 起動ディスクイメージをそのまま書き込む: `gunzip pcv-<ver>.img.gz && sudo dd if=pcv-<ver>.img of=/dev/sdX bs=1M conv=fsync`
  (書き込み先デバイスは必ず確認してください。内容は上書きされます)。
- レガシー BIOS (CSM) で起動する必要があります。
- 起動 USB とは別にデータ用 USB メモリを使う場合は、`mkimage data pcv-data.img 64` で作ったイメージを同様に `dd` します。
  ラベル `PCVDATA` のディスクがあればそちらが優先されます。

### 自分でデータディスクを作る

    mkimage data mydisk.img 256 [rootdir]     # 256 MiB, rootdir の中身を最初から入れる (mtools が必要)

ホストからの読み書きは FAT16 パーティション (LBA 2048 から) なので、mtools で扱えます。

    mdir  -i pcv-data-64MiB.img@@1048576 ::
    mcopy -i pcv-data-64MiB.img@@1048576 hello.bas ::
    mtype -i pcv-data-64MiB.img@@1048576 ::SAVED.TXT

## BASIC から

    MOUNT              ドライブ一覧 (ボリューム名と書き込み可否)
    MOUNT &H81         ドライブ 81h をマウントして切り替える
    FILES              現在のボリュームの内容

## 注意

- ホストから (mtools などで) 書き込むときは、PC-V を終了してから行ってください (同時書き込みは想定していません)。
- BIOS の INT 13h 経由でアクセスするため、ディスクは BIOS が見えるもの (IDE/SATA/USB) に限られます。
