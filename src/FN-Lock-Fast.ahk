; ==============================================================================
; FN-Lock-Fast (AutoHotkey v2.0)
; Zero-delay Fn-Key Lock for Windows 11 (ideal for Redragon K652 Pro Win Mode)
; Keeps Alt+F4, Ctrl+F5, Shift+F3, Win+F1, PrtSc, and unmapped F-keys untouched.
; Repo: https://github.com/maahmd/FN-Lock-Fast
; ==============================================================================

#Requires AutoHotkey v2.0
#SingleInstance Force
#MaxThreadsPerHotkey 1
A_MenuMaskKey := "vkE8"
ListLines false
KeyHistory 0
SendMode "Input"
SetWorkingDir A_ScriptDir

; --- Global State & Defaults ---
global AppName := "FN-Lock-Fast"
global ConfigFile := A_ScriptDir "\config.ini"
global StartupShortcut := A_Startup "\" AppName ".lnk"
global MediaMode := true
global ToggleHotkey := "^!l"
global BrightnessStep := 10
global ShowToolTips := true
global ActiveFKeys := []

global KeyMap := Map(
    "F1",  "BrightnessDown",
    "F2",  "BrightnessUp",
    "F3",  "TaskView",
    "F4",  "SnippingTool",
    "F5",  "FKey",
    "F6",  "FKey",
    "F7",  "MediaPrev",
    "F8",  "MediaPlayPause",
    "F9",  "MediaNext",
    "F10", "VolumeMute",
    "F11", "VolumeDown",
    "F12", "VolumeUp"
)

; --- Initialization (Config -> Hotkeys -> Tray) ---
LoadOrCreateConfig()
InitHotkeys()
BuildTrayMenu()
UpdateTrayTip()

; ==============================================================================
; Dynamic Hotkeys (Zero #HotIf hook overhead, FKey buttons remain 100% native)
; ==============================================================================
InitHotkeys() {
    global KeyMap, MediaMode, ToggleHotkey, ActiveFKeys
    ActiveFKeys := []

    try {
        Hotkey(ToggleHotkey, (*) => ToggleMediaMode(), "On")
    } catch {
        ToggleHotkey := "^!l"
        Hotkey(ToggleHotkey, (*) => ToggleMediaMode(), "On")
        ShowTip("Invalid ToggleHotkey in config.ini; using Ctrl+Alt+L")
    }

    state := MediaMode ? "On" : "Off"
    Loop 12 {
        key := "F" A_Index
        action := Trim(KeyMap.Get(key, "FKey"))
        if (action = "" || action = "FKey")
            continue
        hk := "$" key
        ActiveFKeys.Push(hk)
        Hotkey(hk, HandleKey.Bind(key), state)
    }
}

ToggleMediaMode() {
    global MediaMode, ActiveFKeys
    MediaMode := !MediaMode
    state := MediaMode ? "On" : "Off"
    for hk in ActiveFKeys
        Hotkey(hk, state)
    UpdateTrayTip()
    ShowTip(MediaMode ? "Media Mode: ON" : "F-Keys Mode: ON")
}

; ==============================================================================
; Key Action Dispatcher
; ==============================================================================
HandleKey(keyName, *) {
    global KeyMap, BrightnessStep
    action := Trim(KeyMap.Get(keyName, "FKey"))

    switch action {
        case "", "FKey":        SendInput("{" keyName "}")
        case "BrightnessDown":  BrightnessController.Adjust(-BrightnessStep)
        case "BrightnessUp":    BrightnessController.Adjust(BrightnessStep)
        case "TaskView":        SendInput("#{Tab}")
        case "SnippingTool":    SendInput("#+s")
        case "MediaPrev":       SendInput("{Media_Prev}")
        case "MediaPlayPause":  SendInput("{Media_Play_Pause}")
        case "MediaNext":       SendInput("{Media_Next}")
        case "VolumeMute":      SendInput("{Volume_Mute}")
        case "VolumeDown":      SendInput("{Volume_Down}")
        case "VolumeUp":        SendInput("{Volume_Up}")
        default:
            if (SubStr(action, 1, 5) = "send:") {
                keys := Trim(SubStr(action, 6))
                if (keys != "")
                    SendInput(keys)
            } else if (SubStr(action, 1, 4) = "run:") {
                cmd := Trim(SubStr(action, 5))
                if (cmd != "") {
                    try Run(cmd)
                }
            } else {
                SendInput("{" keyName "}")
            }
    }
}

; ==============================================================================
; Brightness Controller (Windows Power API primary + WMI fallback, throttled)
; ==============================================================================
class BrightnessController {
    static wmi := ""
    static method := ""
    static pendingTarget := -1
    static lastTick := 0
    static lastWriteTick := 0
    static applying := false
    static timerArmed := false
    static dirty := false
    static subVideoGuid := ""
    static brightGuid := ""
    static applyTimer := ObjBindMethod(BrightnessController, "ApplyPending")

    static EnsureGuids() {
        if !IsObject(this.subVideoGuid) {
            this.subVideoGuid := Buffer(16, 0)
            DllCall("ole32\CLSIDFromString", "WStr", "{7516b95f-f776-4464-8c53-06167f40cc99}", "Ptr", this.subVideoGuid, "Int")
        }
        if !IsObject(this.brightGuid) {
            this.brightGuid := Buffer(16, 0)
            DllCall("ole32\CLSIDFromString", "WStr", "{aded5e82-b909-4619-9949-f5d71dac0bcb}", "Ptr", this.brightGuid, "Int")
        }
    }

    static GetPowerMode() {
        buf := Buffer(12, 0)
        if DllCall("kernel32\GetSystemPowerStatus", "Ptr", buf, "Int") {
            acLine := NumGet(buf, 0, "UChar")
            if (acLine = 1)
                return "AC"
            if (acLine = 0)
                return "DC"
        }
        return "BOTH"
    }

    static ReadViaPowerApi(&outVal) {
        this.EnsureGuids()
        activeGuid := 0
        if (DllCall("powrprof\PowerGetActiveScheme", "Ptr", 0, "Ptr*", &activeGuid, "UInt") != 0 || !activeGuid)
            return false
        try {
            val := 0
            fn := (this.GetPowerMode() = "DC") ? "powrprof\PowerReadDCValueIndex" : "powrprof\PowerReadACValueIndex"
            if (DllCall(fn, "Ptr", 0, "Ptr", activeGuid, "Ptr", this.subVideoGuid, "Ptr", this.brightGuid, "UInt*", &val, "UInt") = 0) {
                if (val <= 100) {
                    outVal := Integer(val)
                    return true
                }
            }
            return false
        } finally {
            DllCall("kernel32\LocalFree", "Ptr", activeGuid)
        }
    }

    static SetViaPowerApi(target) {
        this.EnsureGuids()
        activeGuid := 0
        if (DllCall("powrprof\PowerGetActiveScheme", "Ptr", 0, "Ptr*", &activeGuid, "UInt") != 0 || !activeGuid)
            return false
        try {
            mode := this.GetPowerMode()
            okWrite := false
            if (mode = "AC") {
                okWrite := (DllCall("powrprof\PowerWriteACValueIndex", "Ptr", 0, "Ptr", activeGuid, "Ptr", this.subVideoGuid, "Ptr", this.brightGuid, "UInt", target, "UInt") = 0)
            } else if (mode = "DC") {
                okWrite := (DllCall("powrprof\PowerWriteDCValueIndex", "Ptr", 0, "Ptr", activeGuid, "Ptr", this.subVideoGuid, "Ptr", this.brightGuid, "UInt", target, "UInt") = 0)
            } else {
                r1 := DllCall("powrprof\PowerWriteACValueIndex", "Ptr", 0, "Ptr", activeGuid, "Ptr", this.subVideoGuid, "Ptr", this.brightGuid, "UInt", target, "UInt")
                r2 := DllCall("powrprof\PowerWriteDCValueIndex", "Ptr", 0, "Ptr", activeGuid, "Ptr", this.subVideoGuid, "Ptr", this.brightGuid, "UInt", target, "UInt")
                okWrite := (r1 = 0 && r2 = 0)
            }
            if !okWrite
                return false
            return (DllCall("powrprof\PowerSetActiveScheme", "Ptr", 0, "Ptr", activeGuid, "UInt") = 0)
        } finally {
            DllCall("kernel32\LocalFree", "Ptr", activeGuid)
        }
    }

    static GetWMI() {
        if !IsObject(this.wmi)
            this.wmi := ComObjGet("winmgmts:{impersonationLevel=impersonate}!\\.\root\WMI")
        return this.wmi
    }

    static ResetCache() {
        this.wmi := ""
        this.method := ""
    }

    static ReadCurrent() {
        val := 0
        if this.ReadViaPowerApi(&val)
            return val
        for attempt in [1, 2] {
            try {
                for monitor in this.GetWMI().ExecQuery("SELECT CurrentBrightness FROM WmiMonitorBrightness")
                    return Integer(monitor.CurrentBrightness)
                throw Error("No WMI brightness monitor found")
            } catch as err {
                this.ResetCache()
                if (attempt = 2)
                    throw err
            }
        }
    }

    static SetViaWmi(target) {
        for attempt in [1, 2] {
            try {
                if !IsObject(this.method) {
                    for m in this.GetWMI().ExecQuery("SELECT * FROM WmiMonitorBrightnessMethods") {
                        this.method := m
                        break
                    }
                }
                if !IsObject(this.method)
                    throw Error("No WMI brightness method found")
                this.method.WmiSetBrightness(0, target)
                return true
            } catch {
                this.ResetCache()
                if (attempt = 2)
                    return false
            }
        }
        return false
    }

    static Adjust(delta) {
        try {
            now := A_TickCount
            if (this.pendingTarget >= 0 && this.pendingTarget <= 100 && (now - this.lastTick) < 800)
                current := this.pendingTarget
            else
                current := this.ReadCurrent()

            target := Max(0, Min(100, current + delta))
            this.pendingTarget := target
            this.lastTick := A_TickCount
            ShowBrightnessOSD(target)

            if (this.applying) {
                this.dirty := true
            } else if (!this.timerArmed) {
                elapsed := A_TickCount - this.lastWriteTick
                delay := (elapsed >= 40) ? 1 : (40 - elapsed)
                this.timerArmed := true
                SetTimer(this.applyTimer, -delay)
            }
        } catch {
            ShowBrightnessOSD(0, true)
        }
    }

    static ApplyPending() {
        this.timerArmed := false
        if (this.applying) {
            this.dirty := true
            return
        }
        target := this.pendingTarget
        if (target < 0 || target > 100)
            return

        this.applying := true
        this.dirty := false

        try {
            ok := this.SetViaPowerApi(target)
            if !ok
                ok := this.SetViaWmi(target)

            this.lastWriteTick := A_TickCount
            if !ok
                ShowBrightnessOSD(0, true)
        } finally {
            this.applying := false
            if (this.dirty || this.pendingTarget != target) {
                this.dirty := false
                if (!this.timerArmed) {
                    this.timerArmed := true
                    SetTimer(this.applyTimer, -40)
                }
            }
        }
    }
}

; ==============================================================================
; Windows 11-Style Brightness OSD (DPI-Aware + Native DWM Rounded Corners)
; ==============================================================================
ShowBrightnessOSD(percent, unavailable := false) {
    global ShowToolTips
    static osd := "", lblPercent := "", barProgress := ""
    static hideTimer := () => (IsObject(osd) ? osd.Hide() : "")

    if !ShowToolTips
        return

    s := A_ScreenDPI / 96

    if !IsObject(osd) {
        osd := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 -DPIScale")
        osd.BackColor := "262626"
        osd.MarginX := 0
        osd.MarginY := 0

        osd.SetFont("s11 cFFFFFF", "Segoe UI")
        lblPercent := osd.AddText(
            "x" Round(14 * s) " y" Round(12 * s) " w" Round(32 * s) " h" Round(20 * s) " Center 0x200", ""
        )
        barProgress := osd.AddProgress(
            "x" Round(56 * s) " y" Round(20 * s) " w" Round(110 * s) " h" Round(4 * s) " Range0-100 cFFFFFF Background4A4A4A", 0
        )
        osd.SetFont("s15 cE6E6E6", "Segoe UI Symbol")
        osd.AddText(
            "x" Round(176 * s) " y" Round(7 * s) " w" Round(24 * s) " h" Round(30 * s) " Center 0x200", Chr(9788)
        )

        ; Native Windows 11 smooth rounded corners (DWMWA_WINDOW_CORNER_PREFERENCE = 33, DWMWCP_ROUND = 2)
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", osd.Hwnd, "Int", 33, "Int*", 2, "Int", 4)
    }

    lblPercent.Value := unavailable ? "--" : String(percent)
    barProgress.Value := unavailable ? 0 : percent

    w := Round(210 * s)
    h := Round(44 * s)
    MonitorGetWorkArea(MonitorGetPrimary(), &waLeft, &waTop, &waRight, &waBottom)
    x := Floor(waLeft + ((waRight - waLeft - w) / 2))
    y := Floor(waBottom - h - Round(18 * s))

    osd.Show("NA x" x " y" y " w" w " h" h)
    SetTimer(hideTimer, -1000)
}

ShowTip(text, duration := 1200) {
    global ShowToolTips
    static clearTip := () => ToolTip()
    if !ShowToolTips
        return
    ToolTip(text)
    SetTimer(clearTip, -duration)
}

; ==============================================================================
; Tray Menu & Startup Management
; ==============================================================================
BuildTrayMenu() {
    A_TrayMenu.Delete()
    A_TrayMenu.Add("Toggle Media Mode", (*) => ToggleMediaMode())
    A_TrayMenu.Default := "Toggle Media Mode"
    A_TrayMenu.Add("Edit Config", (*) => EditConfig())
    A_TrayMenu.Add("Run at Startup", (*) => ToggleStartup())
    if IsStartupEnabled()
        A_TrayMenu.Check("Run at Startup")
    A_TrayMenu.Add()
    A_TrayMenu.Add("Reload", (*) => Reload())
    A_TrayMenu.Add("Exit", (*) => ExitApp())
}

UpdateTrayTip() {
    global AppName, MediaMode
    state := MediaMode ? "Media Mode: ON" : "F-Keys Mode: ON"
    A_IconTip := AppName " (" state ")"
}

EditConfig() {
    global ConfigFile
    if !FileExist(ConfigFile)
        WriteDefaultConfig()
    try Run('notepad.exe "' ConfigFile '"')
}

IsStartupEnabled() {
    global StartupShortcut
    if !FileExist(StartupShortcut)
        return false
    try {
        FileGetShortcut(StartupShortcut, &target)
        return (target = A_ScriptFullPath)
    } catch {
        return false
    }
}

ToggleStartup() {
    global StartupShortcut
    if IsStartupEnabled() {
        try {
            FileDelete(StartupShortcut)
            A_TrayMenu.Uncheck("Run at Startup")
        } catch {
            ShowTip("Could not remove startup shortcut")
        }
    } else {
        try {
            if FileExist(StartupShortcut)
                FileDelete(StartupShortcut)
            FileCreateShortcut(A_ScriptFullPath, StartupShortcut, A_ScriptDir)
            A_TrayMenu.Check("Run at Startup")
        } catch {
            ShowTip("Could not create startup shortcut")
        }
    }
}

; ==============================================================================
; Configuration (UTF-16 INI for full Unicode support)
; ==============================================================================
LoadOrCreateConfig() {
    global ConfigFile, MediaMode, ToggleHotkey, BrightnessStep, ShowToolTips, KeyMap

    if !FileExist(ConfigFile) {
        WriteDefaultConfig()
        return
    }

    startMedia := Trim(IniRead(ConfigFile, "General", "StartInMediaMode", "1"))
    MediaMode := (startMedia = "1" || startMedia = "true")

    newHotkey := Trim(IniRead(ConfigFile, "General", "ToggleHotkey", "^!l"))
    if (newHotkey != "")
        ToggleHotkey := newHotkey

    step := Trim(IniRead(ConfigFile, "General", "BrightnessStep", "10"))
    if IsInteger(step) {
        step := Integer(step)
        if (step >= 1 && step <= 50)
            BrightnessStep := step
    }

    tips := Trim(IniRead(ConfigFile, "General", "ShowToolTips", "1"))
    ShowToolTips := (tips = "1" || tips = "true")

    Loop 12 {
        key := "F" A_Index
        defaultAction := KeyMap[key]
        val := Trim(IniRead(ConfigFile, "Keys", key, defaultAction))
        if (SubStr(val, 1, 5) = "send:")
            val := "send:" Trim(SubStr(val, 6))
        if (val != "")
            KeyMap[key] := val
    }
}

WriteDefaultConfig() {
    global ConfigFile
    content := "
    (
    ; ==============================================================================
    ; FN-Lock-Fast Configuration
    ; After editing this file, right-click the tray icon and choose "Reload".
    ; ==============================================================================

    [General]
    ; Start in Media Mode (1 = Media Mode ON, 0 = Standard F-Keys ON)
    StartInMediaMode=1

    ; Quick toggle hotkey (AutoHotkey syntax)
    ; Examples: ^!l = Ctrl+Alt+L, ScrollLock = ScrollLock, Pause = Pause
    ToggleHotkey=^!l

    ; Brightness change step per press (1-50)
    BrightnessStep=10

    ; Show notifications for mode changes and brightness (1 = ON, 0 = OFF)
    ShowToolTips=1

    [Keys]
    ; Built-in actions:
    ;   FKey            = Send standard F-key unchanged (not hooked)
    ;   BrightnessDown  = Decrease laptop screen brightness (Power API / WMI)
    ;   BrightnessUp    = Increase laptop screen brightness (Power API / WMI)
    ;   TaskView        = Windows Task View (Win+Tab)
    ;   SnippingTool    = Windows Snipping Tool (Win+Shift+S)
    ;   MediaPrev       = Previous track
    ;   MediaPlayPause  = Play / Pause media
    ;   MediaNext       = Next track
    ;   VolumeMute      = Mute / Unmute audio
    ;   VolumeDown      = Volume Down
    ;   VolumeUp        = Volume Up
    ;
    ; Custom actions:
    ;   send:<keys>     = Send custom AHK key sequence (e.g. send:^+d or send:#e)
    ;   run:<command>   = Launch app/command non-blocking (e.g. run:calc.exe)

    F1=BrightnessDown
    F2=BrightnessUp
    F3=TaskView
    F4=SnippingTool
    F5=FKey
    F6=FKey
    F7=MediaPrev
    F8=MediaPlayPause
    F9=MediaNext
    F10=VolumeMute
    F11=VolumeDown
    F12=VolumeUp
    )"
    FileAppend(content, ConfigFile, "UTF-16")
}