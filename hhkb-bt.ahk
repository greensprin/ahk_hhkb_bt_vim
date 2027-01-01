#Requires AutoHotkey v2.0
#SingleInstance Force
#UseHook

; HHKBはWindowsモード (底面のSW1をOFF) で使う

; ==== 設定 ====
DEVICE_NAME := "HHKB"        ; Bluetooth機器名にこの文字が含まれていれば対象
CHECK_INTERVAL := 3000       ; 接続を確認する間隔 (ミリ秒)
TAP_LIMIT := 400             ; この時間 (ミリ秒) 以内に離したら「短押し」とみなす

; ==== 取りこぼし対策 ====
SendMode "Event"             ; 送信中に自分のキー監視が外れるのを防ぐ
SetKeyDelay -1, -1           ; 送信の待ち時間をなくす
A_MaxHotkeysPerInterval := 300   ; 長押しで警告が出ないようにする
ProcessSetPriority "High"

; ==== HHKBが接続されている間だけ有効にする ====
; DLLは最初に1回だけ読み込み、終了まで保持する (呼び出しごとの解放を防ぐ)
DllCall("LoadLibrary", "Str", "BluetoothApis.dll", "Ptr")

manualOff := false
pressedAt := Map()           ; スペース左右を押した時刻 (組み合わせで使ったら0)
UpdateState()
SetTimer UpdateState, CHECK_INTERVAL

UpdateState() {
    try
        connected := IsBluetoothConnected(DEVICE_NAME)
    catch
        connected := false
    Suspend(manualOff || !connected)
    if A_IsSuspended
        pressedAt.Clear()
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

; ==== Kana → Delete ====
*SC070::Send "{Blind}{Delete}"

; ==== スペース左 (無変換) / 右 (変換) ====
; 短押しで英数 / かな。押している間は下の割り当てが有効になる
; 何もせず長く押して離したときは、何も起きない
*SC07B::LayerDown("SC07B")
*SC07B Up::LayerUp("SC07B", "{vk1A}")    ; 英数 (IMEオフ)
*SC079::LayerDown("SC079")
*SC079 Up::LayerUp("SC079", "{vk16}")    ; かな (IMEオン)

LayerDown(key) {
    if !pressedAt.Has(key)               ; 長押し中の自動リピートは無視する
        pressedAt[key] := A_TickCount
}

LayerUp(key, tapKey) {
    if IsTapPending(key)
        Send tapKey
    if pressedAt.Has(key)                ; 切り替えを送り終えるまで「切り替え待ち」を保つ
        pressedAt.Delete(key)
}

; 組み合わせのキーを送る。離したときに英数 / かなへ切り替わらないよう印を付ける
LayerSend(key, keys) {
    pressedAt[key] := 0
    Send "{Blind}" keys                  ; ShiftやCtrlはそのまま効く
}

; ==== スペース左 + キー ====
#HotIf GetKeyState("SC07B", "P")

; HJKL → 矢印
*h::LayerSend("SC07B", "{Left}")
*j::LayerSend("SC07B", "{Down}")
*k::LayerSend("SC07B", "{Up}")
*l::LayerSend("SC07B", "{Right}")

; I → F2
*i::LayerSend("SC07B", "{F2}")

; N M , . → Home PgDn PgUp End
*n::LayerSend("SC07B", "{Home}")
*m::LayerSend("SC07B", "{PgDn}")
*,::LayerSend("SC07B", "{PgUp}")
*.::LayerSend("SC07B", "{End}")

; 記号キーは日本語配列の位置 (スキャンコード) で指定
*SC027::LayerSend("SC07B", "{Backspace}")  ; [;] → BS
*SC028::LayerSend("SC07B", "{Enter}")      ; [:] → Enter
*SC01B:: {                                 ; [[] → Esc
    SendLevel 1                            ; 他のAutoHotkeyスクリプトのEscにも反応させる
    LayerSend("SC07B", "{Esc}")
}

; A S D → 音量ダウン 音量アップ ミュート
*a::LayerSend("SC07B", "{Volume_Down}")
*s::LayerSend("SC07B", "{Volume_Up}")
*d:: {
    LayerSend("SC07B", "{Volume_Mute}")
    KeyWait "d"                          ; 長押しでミュートの入 / 切が繰り返されるのを防ぐ
}

; ==== スペース右 + キー ====
#HotIf GetKeyState("SC079", "P")
*h::LayerSend("SC079", "{Backspace}")
*j::LayerSend("SC079", "{Enter}")
*l::LayerSend("SC079", "{Delete}")
#HotIf

; ==== 英数 / かなへ切り替わる前に次のキーが来たとき ====
; スペース左右を離す前: 割り当てのないキーなら、先に切り替えてから入力する
; 離した直後 (切り替え待ちの一瞬): 割り当てのあるキーも、先に切り替えてから入力する
; (EnterやBSなど、ここに書いていないキーの動きは変わらない)
COMMON_KEYS := "Space 1 2 3 4 5 6 7 8 9 0 q w e r t y u o p f g z x c v b"
    . " SC00C SC00D SC07D SC01A SC02B SC035 SC073"    ; - ^ ¥ @ ] / \
SetupSwitchFirst("SC07B", "{vk1A}", COMMON_KEYS, "a s d h i j k l n m , . SC01B SC027 SC028")
SetupSwitchFirst("SC079", "{vk16}", COMMON_KEYS . " a s d i k n m , . SC01B SC027 SC028", "h j l")

SetupSwitchFirst(key, tapKey, freeKeys, assignedKeys) {
    HotIf (*) => IsTapPending(key)
    for name in StrSplit(freeKeys, " ")
        Hotkey "*" name, SwitchFirst.Bind(key, tapKey, name)
    HotIf (*) => !GetKeyState(key, "P") && IsTapPending(key)
    for name in StrSplit(assignedKeys, " ")
        Hotkey "*" name, SwitchFirst.Bind(key, tapKey, name)
    HotIf
}

; スペース左右を押してから TAP_LIMIT 以内で、まだ何にも使っていなければ true
IsTapPending(key) {
    t := pressedAt.Get(key, 0)
    return t && A_TickCount - t <= TAP_LIMIT
}

SwitchFirst(key, tapKey, name, *) {
    if IsTapPending(key) {               ; まだ切り替えていなければ、ここで切り替える
        pressedAt[key] := 0              ; 離したときに二重に切り替えない
        Send tapKey
    }
    Send "{Blind}{" name "}"
}

; ==== Ctrl+Alt+F12 で一時停止 / 再開 ====
#SuspendExempt
^!F12:: {
    global manualOff := !manualOff
    UpdateState()
}
#SuspendExempt False
