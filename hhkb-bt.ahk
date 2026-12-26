#Requires AutoHotkey v2.0
#SingleInstance Force
#UseHook

; ==== 設定 ====
DEVICE_NAME := "HHKB"        ; Bluetooth機器名にこの文字が含まれていれば対象
CHECK_INTERVAL := 3000       ; 接続を確認する間隔 (ミリ秒)

; ==== 取りこぼし対策 ====
SendMode "Event"             ; 送信中に自分のキー監視が外れるのを防ぐ
SetKeyDelay -1, -1           ; 送信の待ち時間をなくす
A_MaxHotkeysPerInterval := 300   ; 長押しで警告が出ないようにする
ProcessSetPriority "High"
A_MenuMaskKey := "vkE8"       ; Altのメニュー起動を防ぐ内部キーを、既定の左Ctrlから未割り当てキーに変更

; ==== HHKBが接続されている間だけ有効にする ====
; DLLは最初に1回だけ読み込み、終了まで保持する (呼び出しごとの解放を防ぐ)
DllCall("LoadLibrary", "Str", "BluetoothApis.dll", "Ptr")

manualOff := false
UpdateState()
SetTimer UpdateState, CHECK_INTERVAL

UpdateState() {
    try
        connected := IsBluetoothConnected(DEVICE_NAME)
    catch
        connected := false
    Suspend(manualOff || !connected)
    A_IconTip := "HHKB: " (connected ? "接続中" : "未接続")
        . (manualOff ? " / 手動で停止中" : "")
}

; ペアリング済みの機器を調べ、名前に name を含み接続中のものがあれば true
IsBluetoothConnected(name) {
    params := Buffer(A_PtrSize = 8 ? 40 : 32, 0)
    NumPut("UInt", params.Size, params, 0)
    NumPut("Int", 1, params, 4)      ; 認証済みの機器
    NumPut("Int", 1, params, 8)      ; 登録済みの機器
    NumPut("Int", 1, params, 16)     ; 接続中の機器

    info := Buffer(560, 0)
    NumPut("UInt", info.Size, info, 0)

    hFind := DllCall("BluetoothApis\BluetoothFindFirstDevice", "Ptr", params, "Ptr", info, "Ptr")
    if !hFind
        return false

    found := false
    loop {
        if NumGet(info, 20, "Int") && InStr(StrGet(info.Ptr + 64, 248, "UTF-16"), name) {
            found := true
            break
        }
    } until !DllCall("BluetoothApis\BluetoothFindNextDevice", "Ptr", hFind, "Ptr", info, "Int")

    DllCall("BluetoothApis\BluetoothFindDeviceClose", "Ptr", hFind)
    return found
}

; ==== かな → Delete ====
*RWin::Send  "{Blind}{Delete}"       ; Macモード時 (かなキーが右Windowsになる)
*SC070::Send "{Blind}{Delete}"       ; Windowsモード時

; ==== 左Altの単独押しを無害化 ====
; 左Altを押した直後に未割り当てキー (vkE8) を送り、「Altだけを押して離した」と
; 判定されないようにする。Alt+Tab や Alt+F4 はそのまま使える
~*LAlt::Send "{Blind}{vkE8}"

; ==== 左Alt + キー ====
; {Blind!} はAltだけを外して送る指定 (ShiftやCtrlはそのまま効く)

; HJKL → 矢印
*<!h::Send "{Blind!}{Left}"
*<!j::Send "{Blind!}{Down}"
*<!k::Send "{Blind!}{Up}"
*<!l::Send "{Blind!}{Right}"

; I → F2
*<!i::Send "{Blind!}{F2}"

; N M , . → Home PgDn PgUp End
*<!n::Send "{Blind!}{Home}"
*<!m::Send "{Blind!}{PgDn}"
*<!,::Send "{Blind!}{PgUp}"
*<!.::Send "{Blind!}{End}"

; 記号キーは日本語配列の位置 (スキャンコード) で指定
*<!SC027::Send "{Blind!}{Backspace}"  ; [;] → BS
*<!SC028::Send "{Blind!}{Enter}"      ; [:] → Enter
*<!SC01B:: {                          ; [[] → Esc
    SendLevel 1                       ; 他のAutoHotkeyスクリプトのEscにも反応させる
    Send "{Blind!}{Esc}"
}

; ==== Ctrl+Alt+F12 で一時停止 / 再開 ====
#SuspendExempt
^!F12:: {
    global manualOff := !manualOff
    UpdateState()
}
#SuspendExempt False
