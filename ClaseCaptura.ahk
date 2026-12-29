#Requires AutoHotkey v2.0
#SingleInstance Off
Persistent
CoordMode "Mouse", "Screen"
try DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")

; Una segunda ejecución muestra el panel existente sin terminar su trabajo.
global Captura := 0, CapturaMutex := 0
global MensajeMostrarCaptura := DllCall("RegisterWindowMessageW", "str", "ClaseCaptura.MostrarPanel.v1", "uint")
IniciarClaseCaptura()

^!F9:: {
    if IsObject(Captura)
        Captura.Grabar()
}
^!F10:: {
    if IsObject(Captura)
        Captura.Plegar()
}
^!F11:: {
    if IsObject(Captura)
        Captura.ShowMain(true)
}

IniciarClaseCaptura() {
    global Captura, CapturaMutex, MensajeMostrarCaptura
    try {
        if !MensajeMostrarCaptura
            throw Error("Windows no pudo registrar el mensaje para recuperar el panel.")
        OnMessage(MensajeMostrarCaptura, MostrarInstanciaCaptura)
        if !DllCall("SetWindowTextW", "ptr", A_ScriptHwnd, "str", A_ScriptFullPath " - ClaseCaptura.Receptor.v1")
            throw Error("Windows no pudo preparar la recuperación del panel.")
        name := "Local\ClaseCaptura|" StrReplace(StrLower(A_ScriptFullPath), "\", "|")
        DllCall("SetLastError", "uint", 0)
        CapturaMutex := DllCall("CreateMutexW", "ptr", 0, "int", 0, "str", name, "ptr")
        existing := A_LastError = 183
        if !CapturaMutex
            throw Error("Windows no pudo preparar la instancia de Clase Captura.")
        OnExit(LiberarInstanciaCaptura)
        previous := BuscarInstanciaCaptura(!existing)
        if existing && !previous {
            Loop 15 {
                Sleep(100)
                previous := BuscarInstanciaCaptura()
                if previous
                    break
            }
        }
        if previous {
            acknowledged := 0
            DetectHiddenWindows(true)
            try {
                try acknowledged := SendMessage(MensajeMostrarCaptura, 0, 0, , "ahk_id " previous, , , , 1500)
            } finally {
                DetectHiddenWindows(false)
            }
            if acknowledged != 1 && acknowledged != 2 {
                MsgBox("Hay otra copia de Clase Captura abierta que todavía no admite recuperar el panel de esta forma."
                    "`n`nSi no está grabando ni procesando, ciérrala desde su icono de bandeja → Salir. Si conserva un diálogo de error, pulsa ExitApp allí. Después abre de nuevo este archivo."
                    "`n`nNo se cerró esa copia ni se interrumpió su trabajo.", "Clase Captura · copia anterior", "4096 Iconi")
            }
            ExitApp()
        }
        if existing
            throw Error("Ya hay otra copia iniciándose. Espera un momento y vuelve a abrir el archivo.")
        Captura := ClaseCaptura()
        Captura.ShowStartup()
    } catch as err {
        log := EnvGet("LOCALAPPDATA") "\ClaseCaptura\inicio-error.log"
        try {
            DirCreate(EnvGet("LOCALAPPDATA") "\ClaseCaptura")
            FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") "`n" err.Message "`n" err.Stack "`n`n", log, "UTF-8")
        }
        MsgBox("No se pudo abrir Clase Captura: " err.Message "`n`nRegistro: " log, "Clase Captura · error al iniciar", "4096 Icon!")
        ExitApp(1)
    }
}

BuscarInstanciaCaptura(legacy := false) {
    DetectHiddenWindows(true)
    try {
        for hwnd in WinGetList("ahk_class AutoHotkey") {
            if hwnd = A_ScriptHwnd
                continue
            title := WinGetTitle("ahk_id " hwnd)
            matches := legacy ? InStr(title, A_ScriptFullPath " - AutoHotkey") = 1
                : title = A_ScriptFullPath " - ClaseCaptura.Receptor.v1"
            if matches
                return hwnd
        }
    } finally {
        DetectHiddenWindows(false)
    }
    return 0
}

MostrarInstanciaCaptura(*) {
    global Captura
    if IsObject(Captura) {
        SetTimer(() => Captura.ShowMain(), -1)
        return 1
    }
    ; El constructor mostrará el panel al terminar su arranque.
    return 2
}

LiberarInstanciaCaptura(*) {
    global CapturaMutex
    if CapturaMutex {
        DllCall("CloseHandle", "ptr", CapturaMutex)
        CapturaMutex := 0
    }
}

class ClaseCaptura {
    __New() {
        this.iconSmall := 0,this.iconLarge := 0
        this.StartGraphics()
        this.live := {mode:"working",time:"",system:-1,mic:-1,progress:-1,eta:""},this.bubbleWidth := 40,this.revealX := 0,this.revealY := 0
        iconPath := A_ScriptDir "\assets\captura.ico"
        if FileExist(iconPath) {
            try TraySetIcon(iconPath)
            this.iconSmall := DllCall("LoadImageW","ptr",0,"str",iconPath,"uint",1,"int",16,"int",16,"uint",0x10,"ptr")
            this.iconLarge := DllCall("LoadImageW","ptr",0,"str",iconPath,"uint",1,"int",32,"int",32,"uint",0x10,"ptr")
        }
        this.data := EnvGet("LOCALAPPDATA") "\ClaseCaptura"
        if EnvGet("CLASE_CAPTURA_DATA") != ""
            this.data := EnvGet("CLASE_CAPTURA_DATA")
        DirCreate(this.data)
        this.config := this.data "\ajustes.ini"
        this.python := A_ScriptDir "\.venv\Scripts\python.exe"
        this.job := 0, this.project := "", this.source := "", this.state := "idle", this.starting := false
        this.folded := true, this.mainShown := false, this.iconReady := false
        this.settings := 0, this.review := 0, this.reviewKeys := 0, this.rows := [], this.selected := 0, this.aiWindow := 0
        this.pendingAI := false
        this.dirty := false, this.loading := false, this.buttons := Map(), this.requestStop := false, this.shareVisible := false
        this.windows := Map(), this.sizes := Map(), this.recordButtonsVisible := false, this.needsModel := false
        this.InitQueue(),this.InitResources(),this.InitKeys()
        this.setupJob := 0, this.setupWindow := 0, this.detailsWindow := 0, this.sessionsWindow := 0
        this.historyTask := 0, this.historyRows := [], this.historyShown := [], this.historyLoading := false, this.historyDeleteWnd := 0
        this.coreReady := false, this.modelReady := false, this.environmentState := "unknown"
        this.pendingAction := "", this.primaryMode := "", this.homeError := false, this.failureCode := ""
        this.lastAction := "", this.lastJobDir := "", this.hovered := 0, this.recent := []
        this.settingsPage := "Audio", this.prepareNotes := false
        this.recordingWindow := 0,this.settingsDirty := false
        this.liveWarning := "",this.lastMessage := "Graba una reunión o arrastra aquí un archivo."
        this.cfg := Map("output", A_MyDocuments "\Clase Captura", "model", "small", "device", "auto",
            "language", "auto", "audio", "both", "screen", "0", "fps", "20", "limit", "240",
            "mic_id", "", "system_id", "", "ollama", "", "monitor", "1", "region", "",
            "context", "", "vocabulary", "", "anchor", "1", "vad", "1", "auto_update", "1", "power", "normal", "keys", "1", "folder", "")
        for key, value in this.cfg
            this.cfg[key] := IniRead(this.config, "ajustes", key, value)
        if !this.PowerNames().Has(this.cfg["power"])
            this.cfg["power"] := "normal"
        if IniRead(this.config, "interfaz", "audio_v2", "0") != "1" {
            this.cfg["screen"] := "0"
            IniWrite("0", this.config, "ajustes", "screen")
            IniWrite("1", this.config, "interfaz", "audio_v2")
        }
        ; Antes el límite por defecto era 2 h y cortaba juntas de 3 h: se sube a 4 h si nunca se cambió.
        if IniRead(this.config, "interfaz", "limite_v2", "0") != "1" {
            if this.cfg["limit"] = "120" {
                this.cfg["limit"] := "240"
                IniWrite("240", this.config, "ajustes", "limit")
            }
            IniWrite("1", this.config, "interfaz", "limite_v2")
        }
        lastProject := IniRead(this.config, "sesion", "project", "")
        lastSource := IniRead(this.config, "sesion", "source", "")
        if lastProject != "" && FileExist(lastProject "\proyecto.json")
            this.project := lastProject
        if FileExist(lastSource)
            this.source := lastSource
        Loop Max(0, Integer(IniRead(this.config, "recientes", "count", "0"))) {
            path := IniRead(this.config, "recientes", "p" A_Index, "")
            if FileExist(path "\proyecto.ini")
                this.recent.Push(path)
        }
        if this.project != ""
            this.RememberProject()
        this.InitFolders()
        this.InitUpdates()
        this.Build()
        this.RestoreQueue()
        this.hitTester := ObjBindMethod(this, "HitTest")
        OnMessage(0x84, this.hitTester)
        this.pointerCallback := ObjBindMethod(this, "DockPointer")
        OnMessage(0x201, this.pointerCallback)
        this.hoverCallback := ObjBindMethod(this, "Hover")
        OnMessage(0x200, this.hoverCallback)
        this.wheelCallback := ObjBindMethod(this, "Wheel")
        OnMessage(0x20A, this.wheelCallback)
        if this.source != ""
            this.UpdateSourceLabel()
        this.Tray()
        this.poller := ObjBindMethod(this, "Poll")
        SetTimer(this.poller, 400)
        OnExit(ObjBindMethod(this, "OnExit"))
    }

    Dark(g) {
        if EnvGet("CLASE_CAPTURA_TEST_UI") = "1"
            g.Opt("-Owner -ToolWindow +E0x40000")
        g.BackColor := "0F0F0F"
        g.SetFont("s10 cF1F1F1", "Segoe UI")
        if this.iconSmall
            SendMessage(0x80,0,this.iconSmall,g)
        if this.iconLarge
            SendMessage(0x80,1,this.iconLarge,g)
        try DllCall("dwmapi\DwmSetWindowAttribute", "ptr", g.Hwnd, "uint", 20, "int*", 1, "uint", 4)
        ; Esquinas redondeadas en Windows 11; en Windows 10 no tiene efecto.
        try DllCall("dwmapi\DwmSetWindowAttribute", "ptr", g.Hwnd, "uint", 33, "int*", 2, "uint", 4)
    }

    ThemeControls(g) {
        for hwnd, control in g {
            if control.Type = "DropDownList" || control.Type = "DDL" || control.Type = "ComboBox" {
                try DllCall("uxtheme\SetWindowTheme", "ptr", hwnd, "str", "DarkMode_CFD", "ptr", 0)
            } else if control.Type = "ListView" || control.Type = "Edit" {
                try DllCall("uxtheme\SetWindowTheme", "ptr", hwnd, "str", "DarkMode_Explorer", "ptr", 0)
            }
        }
    }

    Build() {
        g := Gui("-Caption +Border +Resize +AlwaysOnTop +E0x40000", "Captura")
        this.main := g
        this.Dark(g)
        title := g.AddText("x18 y13 w210 h24 +0x100 BackgroundTrans", "Captura")
        this.mainTitle := title
        title.SetFont("s12 bold")
        title.OnEvent("Click", (*) => this.Drag(g))
        this.historyButton := this.Button(g, "", "clock", 280, 8, 32, 32, (*) => this.ShowSessions(), "0F0F0F")
        this.settingsButton := this.Button(g, "", "settings", 318, 8, 32, 32, (*) => this.OpenSettings(), "0F0F0F")
        this.foldButton := this.Button(g, "", "minimize", 356, 8, 32, 32, (*) => this.Plegar(), "0F0F0F")
        this.buttons[this.historyButton.Hwnd].hint := "Tus sesiones"
        this.buttons[this.settingsButton.Hwnd].hint := "Ajustes"
        this.buttons[this.foldButton.Hwnd].hint := "Ocultar (queda un micrófono en el borde de la pantalla)"
        this.recordButton := this.Card(g, "Grabar", "Junta, clase o idea", "mic", 16, 52, 178, 96, (*) => this.OpenRecording(), "FF0033")
        this.importButton := this.Card(g, "Abrir archivo", "Audio o video que ya tienes", "folder", 206, 52, 178, 96, (*) => this.Importar())
        this.steps := this.Button(g, "1", "", 16, 164, 368, 54, 0, "0F0F0F", "steps")
        this.strip := this.Button(g, "", "", 16, 164, 368, 54, (*) => this.ShowQueue(), "181818", "strip")
        this.strip.Visible := false
        this.buttons[this.strip.Hwnd].hint := "Ver lo que se está pasando a texto"
        this.livePanel := this.Button(g, "", "", 16, 52, 368, 166, 0, "0F0F0F", "live")
        this.livePanel.Visible := false
        this.fileLabel := g.AddText("x18 y232 w364 h24 +0x4000 +0x80", "Captura lo importante")
        this.fileLabel.SetFont("s11 bold")
        this.folderChip := this.Button(g, "", "", 252, 230, 130, 26, (*) => this.ChipClicked(), "0F0F0F", "folderchip")
        this.folderChip.Visible := false
        this.subtitle := g.AddText("x18 y258 w364 h40 cAAAAAA", "Graba una reunión o suelta aquí un audio o video.")
        this.message := g.AddEdit("x0 y0 w1 h1 Hidden ReadOnly", this.lastMessage)
        this.progress := g.AddProgress("x16 y224 w368 h2 -Border -E0x200 cFF0033 Background272727", 0)
        this.primaryButton := this.Button(g, "Pasar a texto", "text", 16, 306, 368, 40, (*) => this.PrimaryAction(), "FF0033")
        this.cancelButton := this.Button(g, "Cancelar", "close", 16, 306, 368, 40, (*) => this.Cancelar())
        this.copyButton := this.Button(g, "Copiar", "copy", 16, 356, 116, 34, (*) => this.CopyTranscript())
        this.wordButton := this.Button(g, "Word", "text", 142, 356, 116, 34, (*) => this.ViewDocument())
        this.filesButton := this.Button(g, "Carpeta", "folder", 268, 356, 116, 34, (*) => this.OpenFolder())
        this.buttons[this.copyButton.Hwnd].hint := "Copiar todo el texto para pegarlo donde quieras"
        this.buttons[this.wordButton.Hwnd].hint := "Abrir el documento de Word"
        this.buttons[this.filesButton.Hwnd].hint := "Ver el audio y los archivos de esta sesión"
        this.clock := g.AddText("x18 y400 w270 h20 c8A8A8A", "En tu equipo · sin subir archivos")
        this.clock.SetFont("s9")
        this.detailsButton := this.Button(g, "Detalles", "", 304, 396, 80, 26, (*) => this.ShowDetails(), "0F0F0F")
        this.mainKeys := this.KeyStrip(g, 18, 426, 364, 30, this.MainHints())
        this.mainKeys.Visible := this.cfg["keys"] = "1"
        for control in [this.progress,this.primaryButton,this.cancelButton,this.copyButton,this.wordButton,this.filesButton]
            control.Visible := false
        g.OnEvent("Close", (*) => this.Plegar())
        g.OnEvent("Escape", (*) => this.Plegar())
        g.OnEvent("DropFiles", (guiObj, ctrl, files, x, y) => this.DropFiles(files))
        MonitorGetWorkArea(MonitorGetPrimary(), &left, &top, &right, &bottom)
        x := IniRead(this.config, "ventana", "x", right - 500)
        y := IniRead(this.config, "ventana", "y", bottom - 500)
        if IniRead(this.config, "interfaz", "inicio_v3", "0") != "1" {
            IniWrite(400, this.config, "tamano_main", "w"), IniWrite(430, this.config, "tamano_main", "h")
            IniWrite("1", this.config, "interfaz", "inicio_v3")
        }
        ; La fila de teclas se suma al alto que ya tenía la persona.
        if IniRead(this.config, "interfaz", "teclas_v1", "0") != "1" {
            try IniWrite(Integer(IniRead(this.config, "tamano_main", "h", "430"))+this.KeysHeight(), this.config, "tamano_main", "h")
            IniWrite("1", this.config, "interfaz", "teclas_v1")
        }
        this.RegisterWindow(g, "main", 360, 430+this.KeysHeight(), 400, 430+this.KeysHeight())
        small := Gui("-Caption +AlwaysOnTop +ToolWindow", "Captura · micrófono")
        if EnvGet("CLASE_CAPTURA_TEST_UI") = "1"
            small.Opt("-ToolWindow +E0x40000")
        this.bubble := small
        this.Dark(small)
        this.mic := small.AddText("x0 y0 w40 h40 +0xE +0x100")
        this.mic.OnEvent("ContextMenu", (*) => this.DockMenu())
        small.OnEvent("DropFiles", (guiObj, ctrl, files, x, y) => this.DropFiles(files))
        small.OnEvent("Close", (*) => this.Salir())
        this.micBitmap := 0, this.micState := ""
        this.PaintMic("idle")
    }

    ShowStartup() {
        this.ShowIcon(true)
        ; Abrir la app debe mostrar algo claro, no sólo un ícono en el borde.
        ; Tras una actualización automática vuelve callada al borde, sin interrumpir.
        if EnvGet("CLASE_CAPTURA_SKIP_UPDATE_ONCE") != "1"
            this.ShowMain()
        this.RunPreparation("check")
    }

    IconArea(x, y, &left, &top, &right, &bottom) {
        nearest := MonitorGetPrimary(), distance := 1.0e30
        Loop MonitorGetCount() {
            MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
            d := Max(l-x,0,x-r)**2 + Max(t-y,0,y-b)**2
            if d < distance
                distance := d, nearest := A_Index
        }
        MonitorGetWorkArea(nearest, &left, &top, &right, &bottom)
    }

    ShowIcon(initial := false) {
        if !this.iconReady {
            MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
            x := IniRead(this.config, "icono", "x", r-Round(48*A_ScreenDPI/96))
            y := IniRead(this.config, "icono", "y", (t+b)/2)
            this.iconFree := IniRead(this.config, "icono", "libre", "0") = "1"
        } else
            this.WindowRect(this.bubble, &x, &y, &w, &h)
        this.Place(this.bubble, x, y, this.bubbleWidth, 40, false)
        this.iconReady := true
        this.SnapIcon(this.cfg["anchor"] = "1" && !this.iconFree)
        this.bubble.Show("NoActivate")
        this.WindowRect(this.bubble, &x, &y, &w, &h)
        region := DllCall("CreateRoundRectRgn", "int", 0, "int", 0, "int", w+1, "int", h+1,
            "int", h, "int", h, "ptr")
        if !DllCall("SetWindowRgn", "ptr", this.bubble.Hwnd, "ptr", region, "int", true)
            DllCall("DeleteObject", "ptr", region)
        this.folded := true
    }

    SnapIcon(force := false) {
        this.WindowRect(this.bubble, &x, &y, &w, &h)
        this.IconArea(x+w/2, y+h/2, &l, &t, &r, &b)
        x := Max(l, Min(x, r-w)), y := Max(t, Min(y, b-h))
        gap := Round(6*A_ScreenDPI/96)
        side := Abs(x-l) <= Abs(r-x-w) ? l+gap : r-w-gap
        near := Abs(x-side) <= Round(32*A_ScreenDPI/96)
        if this.cfg["anchor"] = "1" && (force || near)
            x := side, this.iconFree := false
        else
            this.iconFree := true
        WinMove(Round(x), Round(y), , , "ahk_id " this.bubble.Hwnd)
        IniWrite(Round(x), this.config, "icono", "x")
        IniWrite(Round(y), this.config, "icono", "y")
        IniWrite(this.iconFree ? "1" : "0", this.config, "icono", "libre")
    }

    DockPointer(wParam, lParam, msg, hwnd) {
        if hwnd != this.mic.Hwnd && hwnd != this.bubble.Hwnd
            return
        MouseGetPos(&mouseX, &mouseY)
        DllCall("ReleaseCapture")
        SendMessage(0xA1, 2, 0, , "ahk_id " this.bubble.Hwnd)
        MouseGetPos(&endX, &endY)
        if Abs(endX-mouseX)+Abs(endY-mouseY) < 5 {
            this.WindowRect(this.bubble, &left, &top, &width, &height)
            if this.bubbleWidth > 100 && mouseX > left+width-Round(38*A_ScreenDPI/96)
                this.Detener()
            else
                this.ShowMain()
        }
        else
            this.SnapIcon()
        return 0
    }

    DockMenu() {
        options := Menu()
        options.Add("Abrir panel", (*) => this.ShowMain())
        options.Add("Abrir archivo…", (*) => (this.ShowMain(), this.Importar()))
        if IsObject(this.job) && this.job.action = "capture"
            options.Add("Detener y guardar", (*) => this.Detener())
        if IsObject(this.task) || this.queueRunning
            options.Add("Ver qué se pasa a texto", (*) => this.ShowQueue())
        options.Add("Ajustes", (*) => this.OpenSettings())
        options.Add("Salir", (*) => this.Salir())
        options.Show()
    }

    RegisterWindow(g, key, minW, minH, defaultW, defaultH) {
        if !this.sizes.Has(key) {
            try w := Max(minW, Integer(IniRead(this.config, "tamano_" key, "w", defaultW)))
            catch
                w := defaultW
            try h := Max(minH, Integer(IniRead(this.config, "tamano_" key, "h", defaultH)))
            catch
                h := defaultH
            this.sizes[key] := {w: w, h: h}
        }
        this.windows[g.Hwnd] := key
        g.Opt("+Resize +MinSize" minW "x" minH)
        g.OnEvent("Size", (guiObj, mm, w, h) => this.WindowSize(guiObj, key, mm, w, h))
    }

    WindowSize(g, key, minMax, width, height) {
        if minMax = -1 || width < 1 || height < 1
            return
        if minMax = 0
            this.sizes[key] := {w: width, h: height}
        switch key {
            case "main": this.ResizeMain(width, height)
            case "settings": this.ResizeSettings(width, height)
            case "review": this.ResizeReview(minMax, width, height)
        }
        ; Invalidar las zonas expuestas sin ocultar ni reconstruir la ventana.
        DllCall("RedrawWindow", "ptr", g.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x85)
    }

    SaveSizes() {
        for key, size in this.sizes {
            IniWrite(Round(size.w), this.config, "tamano_" key, "w")
            IniWrite(Round(size.h), this.config, "tamano_" key, "h")
        }
    }

    HitTest(wParam, lParam, msg, hwnd) {
        if !this.windows.Has(hwnd) || this.windows[hwnd] != "main"
            return
        if WinGetMinMax("ahk_id " hwnd) != 0
            return
        x := lParam & 0xFFFF, y := (lParam >> 16) & 0xFFFF
        if x >= 0x8000
            x -= 0x10000
        if y >= 0x8000
            y -= 0x10000
        WinGetPos(&left, &top, &width, &height, "ahk_id " hwnd)
        edge := Max(6, Round(7 * A_ScreenDPI / 96))
        atLeft := x < left+edge, atRight := x >= left+width-edge
        atTop := y < top+edge, atBottom := y >= top+height-edge
        if atTop
            return atLeft ? 13 : atRight ? 14 : 12
        if atBottom
            return atLeft ? 16 : atRight ? 17 : 15
        if atLeft
            return 10
        if atRight
            return 11
    }

    MoveControl(control, x, y, width, height) {
        x := Round(x), y := Round(y), width := Max(1, Round(width)), height := Max(1, Round(height))
        control.Move(x, y, width, height)
        if this.buttons.Has(control.Hwnd) {
            d := this.buttons[control.Hwnd]
            if d.width != width || d.height != height {
                d.width := width, d.height := height
                this.PaintButton(control, d.text)
            }
        }
    }

    ResizeMain(width, height) {
        inner := width-32, col := (inner-12)/2, third := (inner-20)/3
        this.MoveControl(this.mainKeys,18,height-34,inner-4,30)
        height -= this.KeysHeight()
        this.mainTitle.Move(18,13,width-150,24)
        this.MoveControl(this.historyButton,width-120,8,32,32)
        this.MoveControl(this.settingsButton,width-82,8,32,32)
        this.MoveControl(this.foldButton,width-44,8,32,32)
        this.MoveControl(this.recordButton,16,52,col,96)
        this.MoveControl(this.importButton,28+col,52,col,96)
        this.MoveControl(this.steps,16,164,inner,54)
        this.MoveControl(this.strip,16,164,inner,54)
        this.MoveControl(this.livePanel,16,52,inner,this.liveCompact ? 104 : 166)
        this.fileLabel.Move(18,232,inner-4-(this.folderChip.Visible ? 132 : 0),24)
        this.MoveControl(this.folderChip,width-148,230,130,26)
        ; Con la fila de compartir el botón principal sube; sin ella queda abajo.
        action := height-(this.shareVisible ? 124 : 82)
        this.subtitle.Move(18,258,inner-4,Max(36,action-266))
        this.progress.Move(16,224,inner,2)
        this.MoveControl(this.primaryButton,16,action,inner,40)
        this.MoveControl(this.cancelButton,16,action,inner,40)
        for i,control in [this.copyButton,this.wordButton,this.filesButton]
            this.MoveControl(control,16+(i-1)*(third+10),height-74,third,34)
        this.clock.Move(18,height-28,Max(150,inner-92),20)
        this.MoveControl(this.detailsButton,width-96,height-33,80,26)
    }

    RecordControls(show) {
        this.recordButtonsVisible := show
        this.PaintMic(show ? "recording" : "idle",show ? "00:00:00" : "")
    }

    CaptureSettingsLayout(g) {
        this.settingsLayout := []
        for hwnd, control in g {
            control.GetPos(&x, &y, &w, &h)
            this.settingsLayout.Push({control: control, x: x, y: y, w: w, h: h})
        }
    }

    ResizeSettings(width,height) {
        sx := width/540,sy := height/580
        for item in this.settingsLayout
            this.MoveControl(item.control,item.x*sx,item.y*sy,item.w*sx,Max(item.h,item.h*sy))
    }

    WindowRect(g, &x, &y, &w, &h) {
        rect := Buffer(16, 0)
        if !DllCall("GetWindowRect", "ptr", g.Hwnd, "ptr", rect)
            throw Error("No se pudo obtener la posición de la ventana.")
        x := NumGet(rect, 0, "int"), y := NumGet(rect, 4, "int")
        w := NumGet(rect, 8, "int")-x, h := NumGet(rect, 12, "int")-y
    }

    ; ¿La persona está usando Captura ahora mismo? Sólo entonces una ventana puede tomar el teclado.
    Attended() {
        owner := 0
        DllCall("GetWindowThreadProcessId", "ptr", DllCall("GetForegroundWindow", "ptr"), "uint*", &owner)
        return owner = DllCall("GetCurrentProcessId", "uint")
    }

    ; Mostrar una ventana sin interrumpir a quien escribe en otro programa.
    Reveal(g, options := "", focus := unset) {
        if !IsSet(focus)
            focus := this.Attended()
        MouseGetPos(&x, &y)
        this.revealX := x, this.revealY := y
        g.Show(options (focus ? "" : " NoActivate"))
        SetTimer(this.keyWatcher,60)
    }

    ; Pasar el mouse por una ventana de Captura le da el teclado; que aparezca bajo el cursor quieto, no.
    FocusOnHover(hwnd) {
        root := DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr")
        if !root || root = this.bubble.Hwnd || this.Attended()
            return
        MouseGetPos(&x, &y)
        if Abs(x-this.revealX)+Abs(y-this.revealY) >= 8
            WinActivate("ahk_id " root)
    }

    Place(g, x, y, w, h, focus := unset) {
        if !IsSet(focus)
            focus := this.Attended()
        scale := A_ScreenDPI / 96
        try x := Round(Number(x))
        catch
            x := 0
        try y := Round(Number(y))
        catch
            y := 0
        nearest := 1, distance := 1.0e30
        Loop MonitorGetCount() {
            MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
            d := (Max(l - x, 0, x - r) ** 2) + (Max(t - y, 0, y - b) ** 2)
            if d < distance
                distance := d, nearest := A_Index
        }
        MonitorGetWorkArea(nearest, &l, &t, &r, &b)
        w := Min(w, Max(1, Floor((r-l)/scale)-20))
        h := Min(h, Max(1, Floor((b-t)/scale)-48))
        x := Max(l, Min(x, r - Round(w * scale)))
        y := Max(t, Min(y, b - Round(h * scale)))
        this.Reveal(g, Format("x{} y{} w{} h{}", Round(x), Round(y), w, h), focus)
        ; Con +Resize el marco también cuenta para mantener el borde visible.
        this.WindowRect(g, &actualX, &actualY, &outerW, &outerH)
        WinMove(Max(l,Min(actualX,r-outerW)), Max(t,Min(actualY,b-outerH)), , , "ahk_id " g.Hwnd)
    }

    Drag(g) {
        DllCall("ReleaseCapture")
        SendMessage(0xA1, 2, 0, , "ahk_id " g.Hwnd)
    }

    Hover(wParam := 0, lParam := 0, msg := 0, hwnd := 0) {
        if msg = 0x200
            this.FocusOnHover(hwnd)
        this.HoverGrid(hwnd)
        next := this.buttons.Has(hwnd) ? hwnd : 0
        if next = this.hovered
            return
        previous := this.hovered, this.hovered := next
        if next && this.buttons[next].hint != ""
            ToolTip(this.buttons[next].hint)
        else
            ToolTip()
        for id in [previous,next]
            if id && this.buttons.Has(id)
                this.PaintButton(this.buttons[id].control,this.buttons[id].text)
    }

    Color(hex) {
        n := Integer("0x" hex)
        return ((n & 255) << 16) | (n & 0xFF00) | ((n >> 16) & 255)
    }

    DestroyGui(g) {
        remove := []
        for hwnd, data in this.buttons {
            if data.gui = g.Hwnd {
                previous := SendMessage(0x172, 0, 0, hwnd)
                if previous
                    DllCall("DeleteObject", "ptr", previous)
                remove.Push(hwnd)
            }
        }
        for hwnd in remove
            this.buttons.Delete(hwnd)
        if this.windows.Has(g.Hwnd)
            this.windows.Delete(g.Hwnd)
        strips := []
        for control in this.keyStrips
            if control.Gui.Hwnd != g.Hwnd
                strips.Push(control)
        this.keyStrips := strips
        g.Destroy()
    }

    Tray() {
        A_IconTip := "Captura · lista"
        tray := A_TrayMenu
        tray.Delete()
        tray.Add("Mostrar Captura", (*) => this.ShowMain())
        tray.Add("Traer al centro de la pantalla", (*) => this.ShowMain(true))
        tray.Add("Plegar / expandir", (*) => this.Plegar())
        tray.Add("Grabar / detener", (*) => this.Grabar())
        tray.Add("Elegir pantalla y audio", (*) => this.OpenRecording())
        tray.Add("Ajustes", (*) => this.OpenSettings())
        tray.Add("Teclas útiles", (*) => this.ShowKeys())
        tray.Add("Actualizaciones", (*) => this.OpenUpdates())
        tray.Add("Ver estado completo", (*) => MsgBox(this.lastMessage, "Estado de Captura", "4096"))
        tray.Add("Salir", (*) => this.Salir())
        tray.Default := "Mostrar Captura"
    }

    ShowMain(center := false) {
        ; Al ocultar el micrófono Windows cambia de ventana activa: preguntar antes.
        focus := this.Attended()
        if !this.folded && this.mainShown && !center {
            this.Reveal(this.main, , focus)
            return
        }
        if this.iconReady {
            this.WindowRect(this.bubble, &ix, &iy, &iw, &ih)
            this.IconArea(ix+iw/2, iy+ih/2, &l, &t, &r, &b)
            scale := A_ScreenDPI/96
            x := ix < (l+r)/2 ? ix+iw+12 : ix-this.sizes["main"].w*scale-12
            y := iy+ih/2-this.sizes["main"].h*scale/2
        } else
            this.main.GetPos(&x, &y)
        this.folded := false
        this.bubble.Hide()
        if DllCall("IsIconic", "ptr", this.main.Hwnd)
            DllCall("ShowWindow", "ptr", this.main.Hwnd, "int", 4)
        if center {
            MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
            scale := A_ScreenDPI/96
            x := l+Max(0,(r-l-this.sizes["main"].w*scale)/2)
            y := t+Max(0,(b-t-this.sizes["main"].h*scale)/2)
        }
        this.Place(this.main, x, y, this.sizes["main"].w, this.sizes["main"].h, focus)
        this.mainShown := true
        if this.pendingAI {
            this.pendingAI := false
            this.Revisar()
            this.ShowAIReview()
        }
    }

    Plegar() {
        if this.folded {
            this.ShowMain()
            return
        }
        this.SaveSizes()
        this.main.Hide()
        if IsObject(this.settings)
            this.settings.Hide()
        if IsObject(this.review)
            this.review.Hide()
        if IsObject(this.aiWindow)
            this.aiWindow.Hide()
        for panel in [this.setupWindow,this.detailsWindow,this.sessionsWindow,this.updateWindow,this.recordingWindow,this.queueWindow,this.resourcesWindow,this.pickerWindow,this.styleWindow,this.keysWindow]
            if IsObject(panel)
                panel.Hide()
        this.ShowIcon()
    }

    Busy() {
        if this.updateApplying {
            this.Tell("La actualización está iniciándose. Captura volverá a abrirse al terminar.")
            return true
        }
        if IsObject(this.historyTask) && this.historyTask.action != "list" {
            this.Tell("Espera a que termine el cambio en el historial.")
            return true
        }
        if this.starting || IsObject(this.job) || (IsObject(this.setupJob) && this.setupJob.mode = "install") {
            this.Tell("Termina o cancela la operación actual primero.")
            return true
        }
        return false
    }

    Tell(text) {
        this.lastMessage := text
        this.message.Value := text
        this.RefreshHome()
    }

    SetButton(control, text, color := "", icon := "") {
        data := this.buttons[control.Hwnd]
        if data.text = text && (color = "" || color = data.color) && (icon = "" || icon = data.icon)
            return
        if icon != ""
            data.icon := icon
        if color != ""
            data.color := color
        this.PaintButton(control,text)
    }

    RefreshHome() {
        working := IsObject(this.job), preparing := IsObject(this.setupJob)
        unfinished := this.Unfinished()
        finished := this.project != "" && FileExist(this.project "\transcripcion.json")
        ; Lo que pasa a texto va aparte: aquí sigue mandando la sesión abierta.
        texting := IsObject(this.task) || this.queueRunning
        queued := texting && IsObject(this.QueuedItem(this.project,this.source))
        title := "¿Empezamos?", hint := "Pulsa Grabar, o arrastra aquí un audio o video que ya tengas."
        action := "", label := "", footer := "En tu equipo · sin subir archivos"
        if working {
            switch this.job.action {
                case "capture":
                    title := this.cfg["screen"] = "1" ? "Grabando pantalla y sesión" : "Grabando tu sesión"
                    hint := this.liveWarning != "" ? this.liveWarning : "Puedes ocultar esta ventana y seguir con tu junta. No hay prisa: graba horas sin problema."
                case "recover": title := "Recuperando tu grabación", hint := "Estamos uniendo lo que alcanzó a grabarse."
                case "notes": title := "Preparando tus notas", hint := "Estamos reuniendo los puntos importantes y los acuerdos."
                case "polish": title := "Revisando el texto", hint := "Verás las sugerencias antes de decidir si aplicarlas."
                default: title := "Guardando los cambios", hint := "Un momento, estamos terminando la tarea."
            }
            footer := this.clock.Text
        } else if preparing && this.setupJob.mode != "notes" {
            title := this.setupJob.mode = "check" ? "Comprobando que todo esté listo" : "Preparando Captura"
            hint := this.setupMessage
            if this.setupJob.mode != "check"
                action := "setup", label := "Ver preparación"
            footer := "Preparación inicial"
        } else if this.homeError {
            title := "Vamos a resolverlo", hint := this.HasProgress() ? "Lo avanzado está guardado: al volver a intentar continuará donde se quedó." : "No se completó la tarea. Puedes intentarlo de nuevo o abrir otro archivo."
            action := "retry", label := "Volver a intentar"
            if this.failureCode = "components_missing" {
                hint := "Hay un componente que necesita preparación.", action := "prepare", label := "Revisar componentes"
            } else if unfinished {
                hint := "Lo que alcanzó a grabarse sigue en tu equipo. Podemos recuperarlo.", action := "recover", label := "Recuperar grabación"
            } else if this.failureCode = "model_missing" {
                hint := "Sólo falta preparar la voz para reconocer el audio.", action := "prepare", label := "Preparar y continuar"
            } else if this.failureCode = "no_speech" {
                hint := "No encontramos voz. Prueba otro audio o cambia el filtro de silencios en Ajustes.", action := "import", label := "Elegir otro archivo"
            } else if InStr(this.lastMessage,"pista de audio") || InStr(this.lastMessage,"archivo existente") {
                hint := "Este archivo no tiene audio que podamos leer. Elige otra grabación.", action := "import", label := "Abrir otro archivo"
            } else if InStr(this.lastMessage,"Ollama") {
                hint := "Las notas con IA necesitan una preparación adicional. Puedes activarlas desde aquí.", action := "notes", label := "Preparar las notas"
            } else if RegExMatch(this.lastMessage,"i)cublas|cudnn|CUDA|NVIDIA") {
                hint := "Puedes transcribir con el procesador del equipo sin preparar una tarjeta gráfica.", action := "cpu", label := "Continuar con el procesador"
            } else if RegExMatch(this.lastMessage,"i)micr[oó]fono|entrada de audio|WASAPI") {
                hint := "No pudimos abrir la entrada de audio. Revisa el micrófono o elige otra fuente.", action := "settings", label := "Revisar el audio"
            } else if RegExMatch(this.lastMessage,"i)Permission|denegado|clase\.docx") {
                hint := "No pudimos guardar un archivo. Cierra el documento si está abierto y revisa la carpeta.", action := "folder", label := "Ver archivos de la sesión"
            } else if RegExMatch(this.lastMessage,"i)ModuleNotFound|No module|dependencia|DLL") {
                hint := "Hay un componente que necesita preparación.", action := "prepare", label := "Revisar componentes"
            }
            footer := "Tus archivos se conservan"
        } else if queued {
            hint := "Mientras tanto puedes grabar o abrir otro audio. Te avisaremos cuando esté listo."
            action := "queue", label := "Ver avance"
        } else if unfinished {
            title := "Tienes una grabación sin terminar", hint := "Captura se cerró antes de guardarla, pero lo grabado sigue aquí."
            action := "recover", label := "Recuperar grabación"
        } else if finished {
            title := "Tu transcripción está lista", hint := "Puedes leerla, escuchar fragmentos, corregir el texto o crear notas."
            count := Integer(IniRead(this.project "\proyecto.ini","estado","segments","0"))
            if count > 0
                hint := "Texto listo · " count " fragmentos · " this.Time(Number(IniRead(this.project "\proyecto.ini","estado","audio_seconds","0")))
            if IniRead(this.project "\proyecto.ini","estado","review_recommended","0") = "1"
                hint .= "`nAudio complejo: revisa los fragmentos dudosos."
            action := "review", label := "Leer el texto"
            if this.queue.Length && !texting
                action := "transcribe", label := "Pasar a texto los siguientes (" this.queue.Length ")"
            footer := "Guardado en tu equipo"
        } else if !this.coreReady {
            title := "Un primer paso y todo listo", hint := "Prepararemos los componentes necesarios. El asistente te acompañará."
            action := "prepare", label := "Preparar Captura"
        } else if this.source != "" {
            title := "Tu archivo está listo", hint := this.project != "" ? "Tu grabación está guardada. Ahora conviértela en texto." : "Ahora conviértelo en texto. De los videos sólo usamos el audio."
            total := this.queue.Length+(IsObject(this.QueuedItem(this.project,this.source)) ? 0 : 1)
            action := "transcribe", label := texting ? "Agregar a la fila" : total > 1 ? "Pasar a texto " total " audios" : "Pasar a texto"
        } else if this.queue.Length && !texting {
            title := this.queue.Length = 1 ? "Tienes un audio en espera" : "Tienes " this.queue.Length " audios en espera"
            hint := "Quedaron pendientes de pasar a texto. Lo avanzado está guardado."
            action := "transcribe", label := "Continuar"
        }
        if !working && !preparing && this.project != "" && IniRead(this.project "\proyecto.ini","estado","recorded_audio","1") = "0" {
            hint := "Video guardado sin audio. Para transcribir una reunión, activa su sonido o el micrófono al grabar."
            action := "folder",label := "Ver archivos de la grabación"
        }
        if this.updateReady != "" && !this.updateDevelopment && !working && !preparing
            footer := this.cfg["auto_update"] = "1" ? "Actualización lista · oculta la ventana para instalar" : "Actualización disponible en Ajustes"
        if this.source != "" && !working && (!preparing || this.setupJob.mode = "notes") && !this.homeError {
            name := this.project != "" ? IniRead(this.project "\proyecto.ini","estado","title","") : ""
            if name = ""
                SplitPath(this.source,&name)
            title := name
        }
        if preparing && this.setupJob.mode = "notes" && !working
            footer := "Preparando notas IA · puedes continuar"
        ; Los botones de compartir sólo aparecen cuando ya hay algo que compartir.
        share := !working && !preparing && !this.homeError && finished
        if this.fileLabel.Text != title
            this.fileLabel.Text := title
        if this.subtitle.Text != hint
            this.subtitle.Text := hint
        this.primaryMode := action
        for control in [this.copyButton,this.wordButton,this.filesButton]
            control.Visible := share
        if share != this.shareVisible {
            this.shareVisible := share
            this.main.GetClientPos(,,&width,&height)
            this.ResizeMain(width,height)
        }
        this.recordButton.Visible := !working,this.importButton.Visible := !working
        this.UpdateStrip(),this.SaveQueue()
        strip := texting || this.queueNotice
        if this.liveCompact != strip {
            this.liveCompact := strip
            this.livePanel.GetPos(,,&liveWidth)
            this.MoveControl(this.livePanel,16,52,liveWidth,strip ? 104 : 166)
        }
        this.strip.Visible := strip
        this.steps.Visible := !working && !strip,this.livePanel.Visible := working
        if working
            this.PaintButton(this.livePanel,"")
        this.SetButton(this.steps,finished ? "3" : this.source != "" ? "2" : "1")
        this.primaryButton.Visible := !working && action != ""
        if action != "" {
            icons := Map("transcribe","text","review","book","import","folder","setup","download","prepare","download","notes","spark",
                "retry","refresh","settings","settings","folder","folder","cpu","arrow","recover","restore","queue","list")
            this.SetButton(this.primaryButton,label,action = "queue" ? "272727" : "FF0033",icons.Get(action,"arrow"))
        }
        this.cancelButton.Visible := working
        if working {
            capturing := this.job.action = "capture"
            this.SetButton(this.cancelButton,capturing ? "Detener y guardar" : "Cancelar",capturing ? "FF0033" : "272727",capturing ? "stop" : "close")
        }
        this.progress.Visible := !working && preparing
        if !working
            this.clock.Text := footer
        this.Enable(this.recordButton,!working && !(preparing && this.setupJob.mode = "install"))
        this.Enable(this.importButton,!working && !(preparing && this.setupJob.mode = "install"))
        ; Un solo botón rojo a la vez: el siguiente paso.
        this.SetButton(this.recordButton,"Grabar",action = "" || action = "queue" ? "FF0033" : "212121")
        this.UpdateQueueWindow(),this.UpdateFolderChip(),this.SetHints(this.mainKeys,this.MainHints())
    }

    Unfinished() {
        if this.project = "" || !FileExist(this.project "\_captura\captura.json")
            return false
        for name in ["grabacion.m4a","grabacion.mp4","audio.flac"]
            if FileExist(this.project "\" name)
                return false
        return IniRead(this.project "\proyecto.ini","estado","audio_removed","0") != "1"
    }

    HasProgress() {
        return this.lastAction = "transcribe" && this.project != "" && FileExist(this.project "\bloques.jsonl")
            && FileGetSize(this.project "\bloques.jsonl") > 0
    }

    CopyTranscript() {
        path := this.project "\transcripcion.txt"
        if !FileExist(path)
            return
        A_Clipboard := FileRead(path,"UTF-8")
        ToolTip("Texto copiado. Pégalo con Ctrl + V."),SetTimer(() => ToolTip(),-2200)
    }

    PrimaryAction() {
        switch this.primaryMode {
            case "transcribe": this.Transcribir()
            case "review": this.Revisar()
            case "queue": this.ShowQueue()
            case "recover": this.StartJob("recover")
            case "import": this.Importar()
            case "setup": this.ShowPreparation()
            case "prepare": this.ShowPreparation()
            case "notes": this.ShowPreparation(true)
            case "retry": this.RetryAction()
            case "settings": this.OpenSettings()
            case "folder": this.OpenFolder()
            case "cpu": this.cfg["device"] := "cpu",this.Persist(),this.RetryAction()
        }
    }

    RetryAction() {
        this.homeError := false
        switch this.lastAction {
            case "capture": this.OpenRecording()
            case "recover": this.StartJob("recover")
            case "notes": this.Notes()
            case "polish": this.Polish()
            case "save": this.SaveReview()
            default: this.Transcribir()
        }
    }

    ShowDetails() {
        if IsObject(this.detailsWindow) {
            this.detailsText.Value := this.lastMessage
            this.Reveal(this.detailsWindow)
            return
        }
        g := Gui("+AlwaysOnTop +Resize +MinSize420x300 +Owner" this.main.Hwnd,"Detalles · Captura")
        this.detailsWindow := g, this.Dark(g)
        heading := g.AddText("x16 y16 w488 h24","Detalles de la última tarea")
        heading.SetFont("s12 bold")
        this.detailsText := g.AddEdit("x16 y52 w488 h215 ReadOnly Multi Background181818 cF1F1F1",this.lastMessage)
        copy := this.Button(g,"Copiar detalles","copy",16,282,150,34,(*) => A_Clipboard := this.lastMessage)
        logs := this.Button(g,"Ver archivos de registro","folder",178,282,200,34,(*) => this.OpenLogs())
        g.OnEvent("Size",(guiObj,mm,w,h) => (heading.Move(16,16,w-32,24),this.detailsText.Move(16,52,w-32,h-116),this.MoveControl(copy,16,h-50,150,34),this.MoveControl(logs,178,h-50,Max(180,w-194),34)))
        g.OnEvent("Close",(*) => g.Hide()), g.OnEvent("Escape",(*) => g.Hide())
        this.Reveal(g,"w520 h332")
    }

    OpenLogs() {
        path := this.lastJobDir != "" ? this.lastJobDir : this.data
        Run('explorer.exe "' path '"')
    }

    RememberProject(project := "") {
        project := project = "" ? this.project : project
        if project = "" || !FileExist(project "\proyecto.ini")
            return
        recent := [project]
        for path in this.recent
            if path != project && FileExist(path "\proyecto.ini")
                recent.Push(path)
        this.recent := recent
        IniWrite(recent.Length,this.config,"recientes","count")
        for i,path in recent
            IniWrite(path,this.config,"recientes","p" i)
    }

    #Include Diseno.ahk
    #Include Sesiones.ahk
    #Include Actualizaciones.ahk
    #Include Grabacion.ahk
    #Include Recursos.ahk
    #Include Cola.ahk
    #Include Teclas.ahk
    #Include Carpetas.ahk

    LoadSession(path) {
        if this.Busy() || !this.CanLeaveReview()
            return false
        if !FileExist(path "\proyecto.ini") {
            this.Tell("La sesión cambió de ubicación. Actualiza el historial o agrega su carpeta.")
            return false
        }
        this.CloseReview(),this.project := path
        this.source := IniRead(path "\proyecto.ini","estado","source","")
        if FileExist(path "\audio.flac")
            this.source := path "\audio.flac"
        if !FileExist(this.source) || IniRead(path "\proyecto.ini","estado","audio_removed","0") = "1"
            this.source := ""
        this.homeError := false
        if IsObject(this.sessionsWindow)
            this.sessionsWindow.Hide()
        this.RememberProject(),this.Tell("Sesión abierta."),this.ShowMain()
        this.UpdateSourceLabel()
        return true
    }

    UpdateSourceLabel() {
        title := this.project != "" ? IniRead(this.project "\proyecto.ini", "estado", "title", "") : ""
        if title = ""
            SplitPath(this.source, &title)
        this.fileLabel.Text := title = "" ? "Ningún archivo seleccionado" : title
        this.RefreshHome()
    }

    SetModelHelp(needed) {
        this.needsModel := needed
        if needed
            this.modelReady := false
        this.RefreshHome()
    }

    DownloadMissingModel() {
        if this.Busy()
            return
        this.pendingAction := "transcribe"
        this.ShowPreparation()
    }

    ChooseMedia() {
        this.main.Opt("+OwnDialogs")
        return FileSelect("M3", , "Abrir audio o vídeo · se conservará sólo el audio", "Medios (*.mp4;*.mkv;*.mov;*.avi;*.webm;*.m4v;*.mpeg;*.mpg;*.mts;*.m2ts;*.ts;*.wmv;*.flv;*.3gp;*.mxf;*.mp3;*.wav;*.m4a;*.aac;*.flac;*.ogg;*.opus;*.wma;*.aif;*.aiff;*.amr;*.m4b;*.mp2;*.ac3;*.caf;*.weba)")
    }

    Importar(path := "") {
        if this.Busy()
            return false
        if path = "" {
            path := this.ChooseMedia()
        }
        if path is Array {
            if path.Length
                this.DropFiles(path)
            return
        }
        if path = "" || !FileExist(path) || InStr(FileExist(path), "D")
            return false
        if !this.CanLeaveReview()
            return false
        this.CloseReview()
        this.project := "", this.source := path
        this.homeError := false
        SplitPath(path, &name)
        this.fileLabel.Text := name
        this.Tell("Archivo abierto. Pulsa Pasar a texto.")
        return true
    }

    DropFiles(files) {
        valid := []
        for path in files
            if FileExist(path) && !InStr(FileExist(path), "D")
                valid.Push(path)
        if !valid.Length {
            this.Tell("Suelta archivos de audio o vídeo, no carpetas.")
            return
        }
        this.ShowMain()
        ; Con la fila en marcha (o grabando) se suman a ella sin cambiar la sesión abierta.
        if IsObject(this.job) || this.queueRunning {
            this.QueueFiles(valid)
            return
        }
        if !this.Importar(valid.RemoveAt(1))
            return
        for path in valid
            if !IsObject(this.QueuedItem("",path))
                this.queue.Push(this.NewQueueItem(path))
        this.RefreshHome()
    }

    OpenProject() {
        if this.Busy() || !this.CanLeaveReview()
            return
        if IsObject(this.sessionsWindow)
            this.sessionsWindow.Hide()
        this.main.Opt("+OwnDialogs")
        folder := DirSelect(, 0, "Selecciona la carpeta de un proyecto")
        if folder = ""
            return
        if !FileExist(folder "\proyecto.ini") {
            this.Tell("Esa carpeta no contiene un proyecto terminado de Clase Captura.")
            return
        }
        this.LoadSession(folder)
    }

    Grabar() {
        if IsObject(this.job) && this.job.action = "capture" {
            this.Detener()
            return
        }
        if this.Busy() || !this.CanLeaveReview()
            return
        if !this.Ready("capture")
            return
        this.CloseReview()
        extra := Map()
        if this.cfg["screen"] = "1" {
        try {
            index := Integer(this.cfg["monitor"])
            if index > MonitorGetCount()
                index := MonitorGetPrimary()
            MonitorGet(index, &x, &y, &r, &b)
            parts := StrSplit(this.cfg["region"], ",")
            if parts.Length = 4 {
                x := Integer(parts[1]), y := Integer(parts[2]), r := x+Integer(parts[3]), b := y+Integer(parts[4])
                ; La región debe seguir intersectando una pantalla conectada.
                visible := false
                Loop MonitorGetCount() {
                    MonitorGet(A_Index, &ml, &mt, &mr, &mb)
                    if x >= ml && y >= mt && r <= mr && b <= mb
                        visible := true
                }
                if !visible
                    throw Error("La región guardada ya no está en una pantalla conectada. Selecciónala otra vez en Ajustes.")
            }
            extra := Map("x", x, "y", y, "width", r-x, "height", b-y)
        } catch as err {
            this.Tell(err.Message)
            return
        }
        }
        this.project := "", this.source := ""
        this.StartJob("capture", extra)
    }

    Detener() {
        if IsObject(this.job) && this.job.action = "capture" {
            FileOpen(this.job.dir "\detener", "w").Close()
            this.requestStop := true
            this.Tell("Deteniendo y guardando la grabación…")
        }
    }

    Ready(action := "") {
        if this.coreReady && FileExist(this.python) && (action != "transcribe" || this.modelReady)
            return true
        if !FileExist(this.python)
            this.coreReady := false
        if action != ""
            this.pendingAction := action
        this.ShowPreparation()
        if this.environmentState = "unknown"
            this.RunPreparation("check")
        return false
    }

    ShowPreparation(notes := false) {
        if notes && !this.coreReady
            notes := false,this.pendingAction := "prepare_notes"
        if this.folded
            this.ShowMain()
        if IsObject(this.setupWindow) {
            if this.prepareNotes = notes || IsObject(this.setupJob) {
                this.Reveal(this.setupWindow)
                return
            }
            this.DestroyGui(this.setupWindow),this.setupWindow := 0
        }
        this.prepareNotes := notes
        if !notes && (this.source != "" || this.queue.Length) && this.pendingAction = ""
            this.pendingAction := "transcribe"
        g := Gui("+AlwaysOnTop +Resize +MinSize440x350 +Owner" this.main.Hwnd,"Preparación · Captura")
        this.setupWindow := g,this.Dark(g)
        title := g.AddText("x20 y20 w460 h30",notes ? "Tus notas, también en tu equipo" : "Dejemos todo listo")
        title.SetFont("s16 bold")
        intro := g.AddText("x20 y66 w460 h66 cAAAAAA",notes ? "Opcional: instala la aplicación de IA y un modelo local. Puede descargar varios GB. Después podrás resumir reuniones y reunir acuerdos." : "Sólo se hace una vez. Descargamos lo necesario para grabar y entender tu voz; necesitas internet y unos minutos. Después todo funciona en tu equipo, sin conexión.")
        this.setupStatus := g.AddText("x20 y154 w460 h60",this.coreReady && !this.modelReady ? "Sólo falta preparar la voz para reconocer tus audios." : "Pulsa Preparar. Nos encargamos del resto.")
        this.setupProgress := g.AddProgress("x20 y230 w460 h3 -Border -E0x200 cFF0033 Background272727",0)
        this.setupStart := this.Button(g,"Preparar y continuar","download",20,258,292,38,(*) => this.RunPreparation(this.prepareNotes ? "notes" : "install"),"FF0033")
        this.setupStop := this.Button(g,"Cancelar","",326,258,154,38,(*) => this.CancelPreparation())
        this.setupDetails := this.Button(g,"Ver detalles","",20,316,132,28,(*) => this.ShowDetails(),"0F0F0F")
        choose := this.Button(g,"Avanzado: elegir Python","",170,316,210,28,(*) => this.ChoosePython(),"0F0F0F")
        g.OnEvent("Size",(guiObj,mm,w,h) => (title.Move(20,20,w-40,30),intro.Move(20,66,w-40,70),this.setupStatus.Move(20,154,w-40,Max(54,h-280)),this.setupProgress.Move(20,h-130,w-40,3),this.MoveControl(this.setupStart,20,h-104,w-208,38),this.MoveControl(this.setupStop,w-174,h-104,154,38),this.MoveControl(this.setupDetails,20,h-46,132,28),this.MoveControl(choose,170,h-46,Min(240,w-190),28)))
        g.OnEvent("Close",(*) => g.Hide()),g.OnEvent("Escape",(*) => g.Hide())
        this.Reveal(g,"w500 h370")
        this.UpdatePreparationUI()
    }

    ChoosePython() {
        if IsObject(this.setupJob)
            return
        this.setupWindow.Opt("+OwnDialogs")
        path := FileSelect(3,,"Elige Python 3.11 o 3.12 de 64 bits","Python (python.exe)")
        if path != ""
            IniWrite(path,this.config,"preparacion","python")
    }

    RunPreparation(mode := "check") {
        if IsObject(this.setupJob) || (IsObject(this.job) && mode != "notes") || (IsObject(this.task) && mode = "install")
            return
        try {
            dir := this.data "\preparacion\" FormatTime(,"yyyyMMdd-HHmmss") "-" A_TickCount
            DirCreate(dir),FileOpen(dir "\latido","w").Close()
            cache := EnvGet("CLASE_CAPTURA_MODELS") != "" ? EnvGet("CLASE_CAPTURA_MODELS") : this.data "\modelos"
            command := '"' A_WinDir '\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "' A_ScriptDir '\Instalar.ps1" -EstadoDir "' dir '"'
            if mode = "notes"
                command .= " -NotasIA"
            else
                command .= ' -Modelo "' this.cfg["model"] '" -ModelosDir "' cache '"'
            if mode = "check"
                command .= " -Comprobar"
            else
                command .= " -PermitirInstalarPython"
            custom := IniRead(this.config,"preparacion","python","")
            if custom != ""
                command .= ' -Python "' custom '"'
            Run(command,A_ScriptDir,"Hide",&pid)
            this.setupJob := {dir:dir,pid:pid,mode:mode,started:A_TickCount},this.setupMessage := "Comprobando lo necesario…"
            this.environmentState := mode = "check" ? "checking" : this.environmentState
            this.homeError := false
            this.UpdatePreparationUI(),this.RefreshHome()
        } catch as err {
            this.setupMessage := "No se pudo iniciar la preparación. " err.Message
            this.environmentState := "error",this.lastMessage := this.setupMessage
            this.UpdatePreparationUI(),this.RefreshHome()
        }
    }

    UpdatePreparationUI() {
        if !IsObject(this.setupWindow)
            return
        active := IsObject(this.setupJob)
        this.Enable(this.setupStart,!active && ((!IsObject(this.job) && !IsObject(this.task)) || this.prepareNotes))
        if !active && IsObject(this.task) && !this.prepareNotes
            this.setupStatus.Text := "Se está pasando un audio a texto. Podrás preparar otros componentes al terminar."
        this.SetButton(this.setupStart,this.environmentState = "error" ? "Reintentar preparación" : "Preparar y continuar")
        this.setupStop.Visible := active
        if active
            this.setupStatus.Text := this.setupMessage
    }

    PollPreparation() {
        if !IsObject(this.setupJob)
            return
        task := this.setupJob
        try FileOpen(task.dir "\latido","w").Close()
        path := task.dir "\estado.ini"
        this.setupMessage := IniRead(path,"estado","message","Comprobando lo necesario…")
        progress := Number(IniRead(path,"estado","progress","0"))
        if IsObject(this.setupWindow) {
            this.setupStatus.Text := this.setupMessage "`n" this.Time((A_TickCount-task.started)//1000)
            this.setupProgress.Value := Max(0,progress)
        }
        if ProcessExist(task.pid) {
            this.progress.Value := Max(0,progress)
            this.RefreshHome()
            return
        }
        status := IniRead(path,"estado","state","error")
        this.setupMessage := IniRead(path,"estado","message","No se pudo completar la comprobación. Puedes reintentar la preparación.")
        this.lastJobDir := task.dir,this.lastMessage := this.setupMessage,this.message.Value := this.setupMessage
        this.setupJob := 0
        if task.mode != "notes" {
            this.coreReady := IniRead(path,"estado","core_ready","0") = "1"
            this.modelReady := IniRead(path,"estado","model_ready","0") = "1"
            this.environmentState := status
        }
        if IsObject(this.setupWindow) {
            this.setupStatus.Text := this.setupMessage
            this.UpdatePreparationUI()
        }
        if status = "ready" || (task.mode = "check" && this.coreReady && this.pendingAction = "capture") {
            if IsObject(this.setupWindow)
                this.setupWindow.Hide()
            if task.mode = "notes" {
                this.Tell("Notas con IA preparadas.")
                if this.coreReady && !IsObject(this.job)
                    this.StartJob("inspect")
            } else {
                action := this.pendingAction,this.pendingAction := ""
                if action = "capture"
                    this.Grabar()
                else if action = "transcribe"
                    this.Transcribir()
                else if action = "inspect"
                    this.StartJob("inspect")
                else if action = "prepare_notes"
                    this.ShowPreparation(true)
                else if action = "history"
                    this.ShowSessions()
            }
        }
        this.RefreshHome()
    }

    CancelPreparation() {
        if IsObject(this.setupJob) {
            FileOpen(this.setupJob.dir "\cancelar","w").Close()
            this.pendingAction := ""
            this.setupMessage := "Terminando el paso actual antes de cancelar…"
            this.UpdatePreparationUI()
        }
    }

    ; Cada trabajo del motor tiene su carpeta: por eso dos pueden avanzar a la vez.
    LaunchEngine(action, project, source, extra := 0, edits := "") {
        dir := this.data "\trabajos\" FormatTime(, "yyyyMMdd-HHmmss") "-" A_TickCount
        while DirExist(dir)
            dir .= "b"
        DirCreate(dir)
        request := dir "\peticion.ini"
        FileOpen(request, "w", "UTF-16").Close()
        fields := this.cfg.Clone()
        fields["action"] := action, fields["project"] := project, fields["source"] := source
        if IsObject(extra)
            for key, value in extra
                fields[key] := value
        fields["ui_pid"] := ProcessExist()
        for key, value in fields
            IniWrite(value, request, "trabajo", key)
        if action = "save"
            FileOpen(dir "\edicion.tsv", "w", "UTF-8").Write(edits)
        FileOpen(dir "\latido", "w").Close()
        command := '"' this.python '" "' A_ScriptDir '\motor.py" "' request '"'
        Run(command, A_ScriptDir, "Hide", &workerPid)
        return {dir: dir, pid: workerPid, action: action, started: A_TickCount, cancelled: 0}
    }

    StartJob(action, extra := 0, edits := "") {
        if this.Busy() || !this.Ready(action)
            return false
        this.starting := true
        try {
            this.job := this.LaunchEngine(action,this.project,this.source,extra,edits),dir := this.job.dir
            this.lastAction := action,this.homeError := false,this.lastJobDir := dir
            this.SetModelHelp(false)
            if action = "save" && IsObject(this.review)
                this.editor.Enabled := false, this.lv.Enabled := false
            this.requestStop := false, this.state := "working"
            this.PaintMic("working")
            this.live := {mode:action = "capture" ? "recording" : "working",time:"00:00:00",system:-1,mic:-1,progress:-1,eta:""},this.liveWarning := ""
            this.Tell("Preparando…")
            if action = "capture" {
                this.RecordControls(true)
                if !this.folded
                    this.Plegar()
            }
            return true
        } catch as err {
            this.homeError := true,this.failureCode := "components_missing"
            this.Tell("No se pudo iniciar: " err.Message)
            return false
        } finally {
            this.starting := false
        }
    }

    Poll() {
        ; El latido va primero: un error en otra parte del ciclo no debe hacer creer al motor que la app se cerró.
        for active in [this.job,this.task]
            if IsObject(active)
                try FileOpen(active.dir "\latido", "w").Close()
        this.PollUpdates()
        this.PollHistory()
        MouseGetPos(&mx,&my,&mw,&mc,2)
        if mc != this.hovered
            this.Hover(0,0,0,mc)
        this.PollPreparation()
        this.PollTask()
        this.PollJob()
        this.UpdateMic()
        this.RefreshResources()
    }

    ; El micrófono del borde resume las dos cosas: lo que se graba y lo que pasa a texto.
    UpdateMic() {
        texting := IsObject(this.task) && this.task.item.percent >= 0 ? this.task.item.percent " %" : ""
        recording := IsObject(this.job) && this.live.mode = "recording"
        if recording
            this.PaintMic("recording",this.live.time,texting)
        else if IsObject(this.job)
            this.PaintMic("working",this.live.progress >= 0 ? this.live.progress " %" : "")
        else
            this.PaintMic(IsObject(this.task) ? "working" : "idle",texting)
        if !IsObject(this.job)
            A_IconTip := IsObject(this.task) ? "Captura · pasando a texto " texting : "Captura · lista"
    }

    PollJob() {
        if !IsObject(this.job)
            return
        job := this.job
        path := job.dir "\estado.ini"
        status := IniRead(path, "estado", "state", "working")
        message := IniRead(path, "estado", "message", "Iniciando el motor…")
        if this.requestStop && status = "recording"
            message := "Finalizando las pistas antes de guardar…"
        progress := IniRead(path, "estado", "progress", "-1")
        seconds := IniRead(path, "estado", "seconds", "0")
        this.state := status
        this.lastMessage := message
        if this.message.Value != message
            this.message.Value := message
        this.progress.Value := Max(0, Min(100, Number(progress)))
        elapsed := (A_TickCount - job.started) // 1000
        clock := status = "recording" ? this.Time(seconds) : this.Time(elapsed)
        percent := Integer(Max(-1, Min(100, Number(progress))))
        this.liveWarning := IniRead(path, "estado", "live_warning", "")
        this.live := {mode: status = "recording" ? "recording" : "working", time: clock, progress: percent,
            system: Integer(IniRead(path, "estado", "level_system", "-1")), mic: Integer(IniRead(path, "estado", "level_mic", "-1")),
            eta: message}
        footer := (status = "recording" ? "Se guarda en tu equipo" : "Llevamos " clock)
        if this.clock.Text != footer
            this.clock.Text := footer
        this.RefreshHome()
        A_IconTip := "Captura · " clock " · " message
        project := IniRead(path, "estado", "project", "")
        if project != "" && project != this.project {
            this.project := project
            ; Guardarlo ya: tras un apagón, al abrir de nuevo se ofrece recuperar la grabación.
            IniWrite(project, this.config, "sesion", "project")
            IniWrite("", this.config, "sesion", "source")
            if job.action = "capture"
                this.FileNewSession(project)
        }
        if job.cancelled && A_TickCount-job.cancelled > 20000 && ProcessExist(job.pid) {
            if MsgBox("El motor todavía está ocupado. ¿Forzar su cierre? Se conservarán los archivos parciales. No se borrará ninguna grabación.", "Cancelar", "YesNo Icon?") = "Yes"
                ProcessClose(job.pid)
            job.cancelled := 0
        }
        if !ProcessExist(job.pid) {
            ; El motor puede terminar entre la lectura anterior y ProcessExist.
            status := IniRead(path, "estado", "state", status)
            message := IniRead(path, "estado", "message", message)
            progress := IniRead(path, "estado", "progress", progress)
            this.progress.Value := Max(0, Min(100, Number(progress)))
            project := IniRead(path, "estado", "project", "")
            if project != ""
                this.project := project
            this.job := 0
            if IsObject(this.review)
                this.editor.Enabled := true, this.lv.Enabled := true
            this.state := "idle"
            this.homeError := status = "error",this.failureCode := IniRead(path,"estado","code","")
            this.RecordControls(false)
            this.clock.Text := "Listo · procesamiento local"
            if status != "done" && status != "error" && status != "cancelled" {
                message := this.CrashNote(job)
            }
            warning := IniRead(path, "estado", "warning", "")
            this.Tell(message (warning != "" ? "`n" warning : ""))
            this.SetModelHelp(IniRead(path, "estado", "code", "") = "model_missing")
            source := IniRead(path, "estado", "source", "")
            if source != ""
                this.source := source
            IniWrite(this.project, this.config, "sesion", "project")
            IniWrite(this.source, this.config, "sesion", "source")
            this.UpdateSourceLabel()
            if status = "done" && (job.action = "capture" || job.action = "recover")
                this.RememberProject()
            if status = "done" && job.action = "capture" && this.folded
                TrayTip("Tu grabación está guardada. Pulsa el micrófono para pasarla a texto.","Captura",1)
            if status = "done" && job.action = "save" {
                this.dirty := false
                if IsObject(this.review)
                    this.review.Title := "Transcripción · guardada"
            }
            if status = "done" && job.action = "inspect"
                this.UpdateDetectedDevices(),this.RefreshRecordingDevices()
            if status = "done" && job.action = "apply_polish" {
                this.CloseReview()
                if !this.folded
                    this.Revisar()
                else
                    TrayTip("Tu transcripción está lista. Pulsa el micrófono para abrirla.","Captura",1)
            }
            if status = "done" && job.action = "polish" {
                if this.folded
                    this.pendingAI := true
                else
                    this.ShowAIReview()
            }
            if status = "error"
                TrayTip("No se completó la tarea. Abre Captura para elegir cómo continuar.", "Captura", 3)
        }
    }

    Time(seconds) {
        return Format("{:02}:{:02}:{:02}", Floor(seconds/3600), Mod(Floor(seconds/60),60), Mod(seconds,60))
    }

    Cancelar() {
        if !IsObject(this.job)
            return
        if this.job.action = "capture" {
            this.Detener()
            return
        }
        FileOpen(this.job.dir "\cancelar", "w").Close()
        this.job.cancelled := A_TickCount
        this.Tell("Cancelación solicitada. Esperando a que el motor cierre sus archivos…")
    }

    OpenFolder() {
        path := this.project != "" ? this.project : this.cfg["output"]
        DirCreate(path)
        Run('explorer.exe "' path '"')
    }

    OpenSettings() {
        if this.folded
            this.ShowMain()
        if IsObject(this.settings) {
            this.Reveal(this.settings)
            return
        }
        g := Gui("+AlwaysOnTop +Resize +Owner" this.main.Hwnd,"Ajustes · Captura")
        this.settings := g,this.fields := Map(),this.settingsGroups := Map(),this.settingsTabs := Map()
        this.Dark(g)
        g.AddText("x20 y18 w500 h28","Hazlo a tu manera").SetFont("s15 bold")
        tabIcons := ["mic","text","gauge","spark","settings"]
        for i,name in ["Audio","Texto","Equipo","Notas IA","Más"]
            this.settingsTabs[name] := this.Button(g,name,tabIcons[i],20+(i-1)*101,62,96,32,ObjBindMethod(this,"SelectSettingsPage",name),"0F0F0F")
        before := this.SettingsSnapshot(g)
        g.AddText("x20 y118 w500 h22","¿Qué quieres grabar?")
        audio := g.AddDropDownList("x20 y144 w500 Choose1",["Micrófono y sonido del equipo","Sólo sonido del equipo","Sólo micrófono","Sin audio (sólo video)"])
        audio.Choose(Map("both",1,"system",2,"mic",3,"none",4).Get(this.cfg["audio"],1)),this.fields["audio"] := audio
        g.AddText("x20 y196 w500 h22","Micrófono")
        this.DeviceDrop(g,"mic_id","microfonos",222)
        g.AddText("x20 y274 w500 h22","Sonido del equipo")
        this.DeviceDrop(g,"system_id","salidas",300)
        g.AddText("x20 y352 w500 h22","Dónde se guardarán tus sesiones")
        this.fields["output"] := g.AddEdit("x20 y378 w394 h28 ReadOnly -Multi -E0x200 Background181818",this.cfg["output"])
        this.Button(g,"Elegir…","folder",428,378,92,30,(*) => this.ChooseOutput())
        this.Button(g,"Buscar micrófonos","mic",20,438,210,34,(*) => this.DetectDevices())
        g.AddText("x246 y442 w274 h42 cAAAAAA","Si conectaste otros auriculares o un micrófono, búscalos aquí.")
        this.CaptureSettingsPage(g,"Audio",before)

        before := this.SettingsSnapshot(g)
        g.AddText("x20 y118 w500 h22","Velocidad o precisión")
        this.modelValues := ["tiny","base","small","medium","large-v3-turbo","large-v3"]
        model := g.AddDropDownList("x20 y144 w370 Choose3",["Muy rápida · para PC modestas","Rápida","Equilibrada (recomendada)","Más precisa · tarda más","Muy precisa · PC potente","Máxima · PC muy potente"])
        for i,value in this.modelValues
            if value = this.cfg["model"]
                model.Choose(i)
        this.fields["model"] := model
        this.Button(g,"Preparar","download",404,144,116,30,(*) => this.DownloadModel())
        g.AddText("x20 y194 w500 h22","Idioma del audio")
        language := g.AddDropDownList("x20 y220 w500 Choose1",["Detectar automáticamente","Español","Inglés"])
        language.Choose(Map("auto",1,"es",2,"en",3).Get(this.cfg["language"],1)),this.fields["language"] := language
        g.AddText("x20 y270 w500 h22","¿De qué tratará? (opcional)")
        this.fields["context"] := g.AddEdit("x20 y296 w500 h48 Multi -VScroll -E0x200 Limit350 Background181818",this.cfg["context"])
        g.AddText("x20 y360 w500 h22","Nombres y palabras que debe reconocer (opcional)")
        this.fields["vocabulary"] := g.AddEdit("x20 y386 w500 h48 Multi -VScroll -E0x200 Limit650 Background181818",this.cfg["vocabulary"])
        g.AddText("x20 y452 w500 h44 cAAAAAA","Por ejemplo: requisitos de un portal de pedidos; nombres de personas, productos o siglas. Más detalle puede necesitar más tiempo y memoria.")
        this.CaptureSettingsPage(g,"Texto",before)

        before := this.SettingsSnapshot(g)
        g.AddText("x20 y112 w500 h22","¿Cuánto puede usar de tu PC al pasar a texto?")
        this.PowerCards(g,20,140,500,100)
        this.PowerTips(g,20,252,500,96)
        this.PcChips(g,20,364,500)
        g.AddText("x20 y434 w500 h22","Cómo procesar el audio")
        device := g.AddDropDownList("x20 y460 w500 Choose1",["Automático (recomendado)","Procesador del equipo","Sólo tarjeta NVIDIA"])
        device.Choose(Map("auto",1,"cpu",2,"cuda",3).Get(this.cfg["device"],1)),this.fields["device"] := device
        this.CaptureSettingsPage(g,"Equipo",before)

        before := this.SettingsSnapshot(g)
        g.AddText("x20 y118 w500 h62 cAAAAAA","Opcional: crea resúmenes, reúne requisitos y distingue acuerdos y pendientes con IA en tu equipo. La transcripción funciona sin esta opción.")
        g.AddText("x20 y202 w500 h22","Modelo de notas")
        available := this.NoteModels()
        ollama := g.AddDropDownList("x20 y228 w500",available)
        ollama.Text := this.cfg["ollama"] = "" ? "Automático (local)" : this.cfg["ollama"],this.fields["ollama"] := ollama
        this.Button(g,"Preparar notas","download",20,284,158,36,(*) => this.ShowPreparation(true))
        this.Button(g,"Abrir Ollama","spark",192,284,158,36,(*) => this.OpenOllama())
        this.Button(g,"Buscar","refresh",364,284,156,36,(*) => this.DetectDevices())
        g.AddText("x20 y346 w500 h80 cAAAAAA","Preparar instala Ollama si falta y busca un modelo local. Si no tienes ninguno, descarga uno: puede ocupar varios GB. Si ya tienes modelos, Automático elige uno instalado.")
        this.CaptureSettingsPage(g,"Notas IA",before)

        before := this.SettingsSnapshot(g)
        dirty := (*) => this.settingsDirty := true
        this.fields["screen"] := this.Switch(g,"Grabar también la pantalla","","screen",20,108,500,38,this.cfg["screen"],dirty)
        names := []
        Loop MonitorGetCount()
            names.Push("Pantalla " A_Index)
        monitor := g.AddDropDownList("x20 y154 w214 Choose1",names)
        try monitor.Choose(Min(Integer(this.cfg["monitor"]),names.Length))
        this.fields["monitor"] := monitor
        this.Button(g,"Elegir región","region",248,154,130,30,(*) => this.ChooseRegion())
        this.Button(g,"Toda","full",392,154,128,30,(*) => this.ClearRegion())
        this.regionLabel := g.AddText("x20 y198 w500 h22 cAAAAAA",this.cfg["region"] = "" ? "Pantalla completa" : "Región: " this.cfg["region"])
        g.AddText("x20 y244 w90 h22","Fluidez")
        fps := g.AddDropDownList("x110 y238 w86 Choose2",["15","20","30"])
        fps.Choose(this.cfg["fps"] = "15" ? 1 : this.cfg["fps"] = "30" ? 3 : 2),this.fields["fps"] := fps
        g.AddText("x236 y244 w214 h22","Detener sola a los (minutos)")
        this.fields["limit"] := g.AddEdit("x454 y238 w66 Number Background181818",this.cfg["limit"])
        this.fields["anchor"] := this.Switch(g,"Pegar el micrófono al borde de la pantalla","","arrow",20,292,500,38,this.cfg["anchor"],dirty)
        this.fields["vad"] := this.Switch(g,"Saltar los silencios al pasar a texto","","speaker",20,338,500,38,this.cfg["vad"],dirty)
        g.AddText("x20 y386 w500 h22 cAAAAAA","Si faltan frases en voces muy bajas, apaga «Saltar los silencios».")
        this.Button(g,"Teclas útiles","keyboard",20,424,240,34,(*) => this.ShowKeys())
        this.Button(g,"Actualizaciones","refresh",280,424,240,34,(*) => this.OpenUpdates())
        this.CaptureSettingsPage(g,"Más",before)

        this.Button(g,"Revisar preparación","check",20,526,208,36,(*) => this.ShowPreparation())
        this.Button(g,"Guardar","check",254,526,126,36,(*) => this.SaveSettings(true),"FF0033")
        this.Button(g,"Cerrar","",394,526,126,36,(*) => g.Hide())
        g.OnEvent("Close",(*) => g.Hide()),g.OnEvent("Escape",(*) => g.Hide())
        this.ThemeControls(g),this.CaptureSettingsLayout(g)
        this.RegisterWindow(g,"settings",500,550,540,580)
        this.SelectSettingsPage(this.settingsPage)
        this.main.GetPos(&x,&y)
        this.Place(g,x,y,this.sizes["settings"].w,this.sizes["settings"].h)
        for hwnd,control in g {
            if control.Type = "Edit" || control.Type = "DropDownList" || control.Type = "ComboBox"
                control.OnEvent("Change",(*) => this.settingsDirty := true)
            else if control.Type = "CheckBox"
                control.OnEvent("Click",(*) => this.settingsDirty := true)
        }
        this.settingsDirty := false
    }

    SettingsSnapshot(g) {
        result := Map()
        for hwnd,control in g
            result[hwnd] := true
        return result
    }

    CaptureSettingsPage(g,name,before) {
        controls := []
        for hwnd,control in g
            if !before.Has(hwnd)
                controls.Push(control)
        this.settingsGroups[name] := controls
    }

    SelectSettingsPage(name,*) {
        this.settingsPage := name
        for page,controls in this.settingsGroups {
            for control in controls
                control.Visible := page = name
            this.SetButton(this.settingsTabs[page],page,page = name ? "353535" : "0F0F0F")
        }
    }

    ChooseOutput() {
        this.settings.Opt("+OwnDialogs")
        folder := DirSelect(this.cfg["output"],1,"Dónde guardar tus sesiones")
        if folder != ""
            this.fields["output"].Value := folder
    }

    DeviceDrop(g,key,section,y) {
        options := this.DeviceOptions(section)
        control := g.AddDropDownList("x20 y" y " w500 Choose1",options.names)
        for i,value in options.ids
            if value = this.cfg[key]
                control.Choose(i)
        this.fields[key] := {control:control,ids:options.ids}
    }

    DeviceOptions(section) {
        names := ["Predeterminado del equipo"],ids := [""]
        file := this.data "\dispositivos.ini"
        Loop Integer(IniRead(file,section,"count","0")) {
            names.Push(IniRead(file,section,"name" A_Index,"Dispositivo " A_Index))
            ids.Push(IniRead(file,section,"id" A_Index,""))
        }
        return {names:names,ids:ids}
    }

    SaveSettings(hide := false) {
        if !IsObject(this.settings)
            return false
        if IsObject(this.job) || (IsObject(this.setupJob) && this.setupJob.mode != "check") {
            this.Tell("Espera a que termine la tarea para cambiar los ajustes.")
            return false
        }
        try {
            f := this.fields,previousModel := this.cfg["model"]
            limit := Integer(f["limit"].Value)
            if limit < 1 || limit > 600
                throw Error("Elige entre 1 y 600 minutos (10 horas).")
            output := Trim(f["output"].Value)
            if !RegExMatch(output,"i)^(?:[a-z]:\\|\\\\)") || InStr(output,'"')
                throw Error("Elige una carpeta donde guardar tus sesiones.")
            this.cfg["output"] := output,this.cfg["limit"] := limit
            this.cfg["audio"] := ["both","system","mic","none"][f["audio"].Value]
            if f["audio"].Value = 4
                f["screen"].Value := 1
            this.cfg["screen"] := f["screen"].Value,this.cfg["monitor"] := f["monitor"].Value
            this.cfg["device"] := ["auto","cpu","cuda"][f["device"].Value]
            this.cfg["language"] := ["auto","es","en"][f["language"].Value]
            this.cfg["model"] := this.modelValues[f["model"].Value],this.cfg["fps"] := f["fps"].Text
            this.cfg["ollama"] := Trim(f["ollama"].Text)
            if this.cfg["ollama"] = "Automático (local)"
                this.cfg["ollama"] := ""
            this.cfg["context"] := Trim(RegExReplace(f["context"].Value,"[\r\n]+"," "))
            this.cfg["vocabulary"] := Trim(RegExReplace(f["vocabulary"].Value,"[\r\n]+"," "))
            this.cfg["anchor"] := f["anchor"].Value,this.cfg["vad"] := f["vad"].Value
            for key in ["mic_id","system_id"]
                this.cfg[key] := f[key].ids[f[key].control.Value]
            this.Persist()
            this.settingsDirty := false
            if hide
                this.settings.Hide()
            this.Tell("Ajustes guardados.")
            if previousModel != this.cfg["model"] {
                this.modelReady := false
                this.RunPreparation("check")
            }
            return true
        } catch as err {
            MsgBox(err.Message,"Revisa este ajuste","4096 Iconi")
            return false
        }
    }

    Persist() {
        for key, value in this.cfg
            IniWrite(value, this.config, "ajustes", key)
    }

    DownloadModel() {
        if this.SaveSettings()
            this.ShowPreparation()
    }

    DetectDevices() {
        if this.SaveSettings()
            this.StartJob("inspect")
    }

    UpdateDetectedDevices() {
        if !IsObject(this.settings) || !this.fields.Has("ollama") || !this.fields.Has("mic_id") || !this.fields.Has("system_id")
            return
        for key,section in Map("mic_id","microfonos","system_id","salidas") {
            options := this.DeviceOptions(section)
            item := this.fields[key]
            item.control.Delete(),item.control.Add(options.names),item.ids := options.ids
            item.control.Choose(1)
            for i,value in item.ids
                if value = this.cfg[key]
                    item.control.Choose(i)
        }
        available := this.NoteModels()
        this.fields["ollama"].Delete(),this.fields["ollama"].Add(available)
        this.fields["ollama"].Text := this.cfg["ollama"] = "" ? "Automático (local)" : this.cfg["ollama"]
    }

    NoteModels() {
        names := ["Automático (local)"],known := false
        for name in StrSplit(IniRead(this.data "\dispositivos.ini","ollama","models",""),"|") {
            if name != ""
                names.Push(name)
            known := known || name = this.cfg["ollama"]
        }
        ; Conservar el modelo guardado aunque Ollama no esté abierto.
        if this.cfg["ollama"] != "" && !known
            names.Push(this.cfg["ollama"])
        return names
    }

    ClearRegion() {
        if this.Busy()
            return
        this.cfg["region"] := ""
        this.regionLabel.Text := "Captura: pantalla completa"
        this.Persist()
    }

    ChooseRegion() {
        if this.Busy() || !this.SaveSettings()
            return
        selected := this.SelectCaptureRegion(this.settings)
        if selected != "" {
            this.cfg["region"] := selected,this.Persist()
            this.regionLabel.Text := "Región: " selected
        }
    }

    SelectCaptureRegion(owner) {
        if this.Busy()
            return ""
        owner.Hide(), this.main.Hide(), this.bubble.Hide()
        selected := ""
        overlay := Gui("-Caption +AlwaysOnTop +ToolWindow -DPIScale", "Seleccionar región")
        overlay.BackColor := "4B87D1"
        cancelled := false
        overlay.OnEvent("Escape", (*) => cancelled := true)
        x0 := SysGet(76), y0 := SysGet(77), w0 := SysGet(78), h0 := SysGet(79)
        overlay.Show(Format("x{} y{} w{} h{}", x0,y0,w0,h0))
        WinSetTransparent(60, overlay)
        ToolTip("Arrastra una región dentro de una pantalla. Esc para cancelar.")
        outline := Gui("-Caption +AlwaysOnTop +ToolWindow -DPIScale")
        outline.BackColor := "FF0033"
        try {
            while !GetKeyState("LButton", "P") && !cancelled
                Sleep(20)
            MouseGetPos(&x, &y)
            while GetKeyState("LButton", "P") && !cancelled {
                MouseGetPos(&endX, &endY)
                outline.Show(Format("x{} y{} w{} h{} NoActivate", Min(x,endX),Min(y,endY),Max(1,Abs(x-endX)),Max(1,Abs(y-endY))))
                WinSetTransparent(80, outline)
                Sleep(25)
            }
            if !cancelled && IsSet(endX) && Abs(x-endX) >= 16 && Abs(y-endY) >= 16 {
                selected := Format("{},{},{},{}",Min(x,endX),Min(y,endY),Abs(x-endX),Abs(y-endY))
            }
        } finally {
            ToolTip(), outline.Destroy(), overlay.Destroy()
            if this.folded
                this.bubble.Show("NoActivate")
            else
                this.main.Show()
            owner.Show()
        }
        return selected
    }

    Revisar() {
        if this.Busy()
            return
        if this.project = "" || !FileExist(this.project "\segmentos.tsv") {
            this.Tell("Primero transcribe una grabación o abre un proyecto.")
            return
        }
        if IsObject(this.review) {
            this.Reveal(this.review)
            return
        }
        this.rows := [], this.selected := 0, this.dirty := false
        for line in StrSplit(FileRead(this.project "\segmentos.tsv", "UTF-8"), "`n", "`r") {
            fields := StrSplit(line, "`t", , 3)
            if fields.Length = 3
                this.rows.Push(fields)
        }
        g := Gui("+AlwaysOnTop +Resize", "Transcripción · Captura")
        this.review := g
        this.Dark(g)
        this.lv := g.AddListView("x16 y16 w788 h290 -Multi -Hdr -E0x200 Background181818 cF1F1F1", ["Tiempo", "Texto"])
        for row in this.rows
            this.lv.Add(, this.Time(Floor(Number(row[1]))), row[3])
        this.lv.ModifyCol(1, 100), this.lv.ModifyCol(2, 650)
        this.lv.OnEvent("ItemSelect", (ctrl,row,selected) => this.SelectRow(row,selected))
        this.lv.OnEvent("DoubleClick", (ctrl,row) => this.FocusEditor(row))
        this.editor := g.AddEdit("x16 y320 w788 h110 Multi WantTab -E0x200 Background212121 cF1F1F1")
        this.editor.SetFont("s12", "Segoe UI")
        this.editor.OnEvent("Change", (*) => this.MarkDirty())
        this.reviewButtons := []
        for i, data in [["Guardar","save",(*) => this.SaveReview()], ["Escuchar","play",(*) => this.Listen()],
            ["Copiar todo","copy",(*) => this.CopyTranscript()], ["Abrir en Word","text",(*) => this.ViewDocument()],
            ["Crear resumen","spark",(*) => this.Notes()], ["Corregir con IA","rename",(*) => this.Polish()], ["Ver original","clock",(*) => this.ViewOriginal()]]
            this.reviewButtons.Push(this.Button(g, data[1], data[2], 16+(i-1)*110, 448, 104, 38, data[3], i = 1 ? "FF0033" : "272727"))
        this.reviewHint := g.AddText("x16 y500 w788 h40 cAAAAAA", "Pulsa una frase para corregirla abajo y luego Guardar. Escuchar reproduce 15 segundos desde esa frase.")
        this.reviewKeys := this.KeyStrip(g, 16, 540, 788, 30, [[["Ctrl","S"],"Guardar"],[["Ctrl","Espacio"],"Escuchar la frase"],[["F1"],"Más"]])
        this.reviewKeys.Visible := this.cfg["keys"] = "1"
        g.OnEvent("Close", (*) => this.HideReview())
        g.OnEvent("Escape", (*) => this.HideReview())
        this.ThemeControls(g)
        this.RegisterWindow(g, "review", 600, 460+this.KeysHeight(), 820, 550+this.KeysHeight())
        this.main.GetPos(&x, &y)
        this.Place(g, x, y, this.sizes["review"].w, this.sizes["review"].h)
        if this.rows.Length {
            this.lv.Modify(1, "Select Focus")
            this.SelectRow(1, true)
        }
    }

    ResizeReview(minMax, width, height) {
        if minMax = -1 || !IsObject(this.reviewKeys)
            return
        this.MoveControl(this.reviewKeys,16,height-34,Min(460,width-32),30)
        height -= this.KeysHeight()
        columns := width >= 1000 ? 7 : 4
        rows := Ceil(this.reviewButtons.Length/columns)
        listHeight := Max(140,height-210-rows*44)
        this.lv.Move(16,16,width-32,listHeight)
        this.editor.Move(16,listHeight+30,width-32,100)
        this.lv.ModifyCol(2, Max(180, width-148))
        for i, btn in this.reviewButtons {
            this.MoveControl(btn, 16+Mod(i-1,columns)*((width-22)/columns),height-52-rows*44+Floor((i-1)/columns)*44,(width-22)/columns-10,38)
        }
        this.reviewHint.Move(16,height-50,width-32,40)
    }

    SelectRow(row, selected) {
        if !selected || row < 1
            return
        this.CommitRow()
        this.selected := row, this.loading := true
        this.editor.Value := this.rows[row][3]
        this.loading := false
    }

    FocusEditor(row) {
        if row > 0 {
            if this.selected != row
                this.SelectRow(row, true)
            this.editor.Focus()
        }
    }

    MarkDirty() {
        if !this.loading && this.selected > 0 && this.editor.Value != this.rows[this.selected][3] {
            this.dirty := true
            this.review.Title := "Transcripción · cambios sin guardar"
        }
    }

    CommitRow() {
        if this.selected > 0 && IsObject(this.review) {
            text := Trim(RegExReplace(this.editor.Value, "[\r\n\t]+", " "))
            this.rows[this.selected][3] := text
            this.lv.Modify(this.selected, , , text)
        }
    }

    SaveReview() {
        if this.Busy()
            return
        this.CommitRow()
        text := ""
        for row in this.rows
            text .= (text = "" ? "" : "`n") row[1] "`t" row[2] "`t" row[3]
        this.StartJob("save", 0, text)
    }

    Listen() {
        if this.selected > 0
            this.StartJob("preview", Map("start",this.rows[this.selected][1]))
    }

    ; La IA de notas y el paso a texto juntos ahogarían la PC.
    WaitForText() {
        if !IsObject(this.task)
            return false
        this.Flash("Podrás usar la IA cuando termine de pasar a texto «" this.task.item.title "».")
        return true
    }

    Notes() {
        if this.WaitForText()
            return
        if this.dirty {
            this.Tell("Guarda la edición antes de crear notas.")
            return
        }
        this.StartJob("notes")
    }

    ViewDocument() {
        path := this.project "\clase.docx"
        if FileExist(path)
            Run('"' path '"')
    }

    Polish() {
        if this.Busy() || this.WaitForText()
            return
        if this.dirty {
            MsgBox("Guarda la edición antes de solicitar la revisión con IA.", "Revisión", "4096 Iconi")
            return
        }
        this.StartJob("polish")
    }

    OpenOllama() {
        path := EnvGet("LOCALAPPDATA") "\Programs\Ollama\ollama app.exe"
        if FileExist(path)
            Run('"' path '"')
        else
            MsgBox("Abre Ollama desde Inicio. Si no está instalado, la transcripción seguirá funcionando; sólo la revisión y los apuntes necesitan ese componente.", "Ollama local", "4096 Iconi")
    }

    ViewOriginal() {
        path := this.project "\transcripcion-original.txt"
        if FileExist(path)
            Run('notepad.exe "' path '"')
    }

    ShowAIReview() {
        path := this.project "\revision-ia.tsv"
        rows := []
        for line in StrSplit(FileRead(path, "UTF-8"), "`n", "`r") {
            fields := StrSplit(line, "`t", , 3)
            if fields.Length = 3
                rows.Push(fields)
        }
        if !rows.Length {
            MsgBox("La revisión no propuso cambios que superaran las comprobaciones. Se conserva el texto actual.", "Revisión con IA", "4096 Iconi")
            return
        }
        if IsObject(this.aiWindow)
            this.DestroyGui(this.aiWindow)
        g := Gui("+AlwaysOnTop +Resize +MinSize700x430 +Owner" this.review.Hwnd, "Revisión con IA · comparar antes de aplicar")
        this.aiWindow := g
        this.Dark(g)
        title := g.AddText("x16 y16 w880 h30", "Sugerencias de IA local")
        title.SetFont("s15 bold")
        hint := g.AddText("x16 y52 w880 h42 cAAAAAA", "Comprueba los cambios contra el audio. La IA puede equivocarse; no se aplicó nada todavía. Se conservará el original.")
        list := g.AddListView("x16 y102 w880 h265 Background181818 cF1F1F1", ["Tiempo", "Texto actual", "Propuesta"])
        for row in rows
            list.Add(, row*)
        list.ModifyCol(1,80), list.ModifyCol(2,380), list.ModifyCol(3,380)
        apply := this.Button(g, "Aplicar sugerencias", "check", 16, 385, 280, 38, (*) => this.ApplyAI(), "FF0033")
        close := this.Button(g, "Conservar texto actual", "", 310, 385, 280, 38, (*) => g.Hide())
        g.OnEvent("Size", (guiObj,mm,w,h) => this.ResizeAI(mm,w,h,title,hint,list,apply,close))
        g.OnEvent("Close", (*) => g.Hide())
        g.OnEvent("Escape", (*) => g.Hide())
        this.ThemeControls(g)
        this.Reveal(g,"w912 h445")
    }

    ResizeAI(minMax,w,h,title,hint,list,apply,close) {
        if minMax = -1
            return
        title.Move(16,16,w-32,30), hint.Move(16,52,w-32,42)
        list.Move(16,102,w-32,h-180)
        list.ModifyCol(2,Max(220,(w-130)/2)), list.ModifyCol(3,Max(220,(w-130)/2))
        this.MoveControl(apply,16,h-60,(w-48)/2,38)
        this.MoveControl(close,32+(w-48)/2,h-60,(w-48)/2,38)
    }

    ApplyAI() {
        if this.Busy()
            return
        if this.dirty {
            MsgBox("Hay cambios pendientes en el editor. Guárdalos y genera otra revisión.", "Revisión", "4096 Iconi")
            return
        }
        this.aiWindow.Hide()
        this.StartJob("apply_polish")
    }

    CanLeaveReview() {
        return !this.dirty || MsgBox("Hay cambios de texto sin guardar. ¿Descartarlos?", "Transcripción", "YesNo Icon?") = "Yes"
    }

    HideReview() {
        this.CommitRow()
        this.SaveSizes()
        this.review.Hide()
    }

    CloseReview() {
        if IsObject(this.aiWindow)
            this.DestroyGui(this.aiWindow)
        this.aiWindow := 0
        if IsObject(this.review)
            this.DestroyGui(this.review)
        this.review := 0, this.dirty := false, this.selected := 0, this.reviewKeys := 0
    }

    Salir() {
        if IsObject(this.historyTask) && this.historyTask.action != "list" {
            this.Tell("El historial está guardando un cambio. Espera un momento y vuelve a pulsar Salir.")
            return
        }
        if IsObject(this.setupJob) {
            this.CancelPreparation()
            this.Tell("Espera a que termine el paso actual y vuelve a pulsar Salir.")
            return
        }
        if IsObject(this.job) {
            if this.job.action = "capture"
                this.Detener()
            else
                this.Cancelar()
            this.Tell("Espera a que se guarden los archivos y vuelve a pulsar Salir.")
            return
        }
        if (IsObject(this.task) || this.queueRunning)
            && MsgBox("Todavía se está pasando a texto.`n`n¿Salir de todos modos? Lo avanzado queda guardado y podrás continuar al volver a abrir Captura.","Captura","YesNo Icon? 4096") != "Yes"
            return
        if this.CanLeaveReview()
            ExitApp()
    }

    OnExit(*) {
        if IsObject(this.updateJob)
            try FileOpen(this.updateJob.dir "\cancelar","w").Close()
        for icon in [this.iconSmall,this.iconLarge]
            if icon
                try DllCall("DestroyIcon","ptr",icon)
        if IsObject(this.historyTask)
            try FileOpen(this.historyTask.dir "\cancelar","w").Close()
        try this.SaveSizes()
        try IniWrite(this.project,this.config,"sesion","project")
        try IniWrite(this.source,this.config,"sesion","source")
        if IsObject(this.job) {
            try FileOpen(this.job.dir (this.job.action = "capture" ? "\detener" : "\cancelar"), "w").Close()
        }
        if IsObject(this.task)
            try FileOpen(this.task.dir "\cancelar","w").Close()
        if !this.folded {
            this.main.GetPos(&x,&y)
            try IniWrite(x,this.config,"ventana","x")
            try IniWrite(y,this.config,"ventana","y")
        }
    }
}
