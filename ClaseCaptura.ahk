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
        this.data := EnvGet("LOCALAPPDATA") "\ClaseCaptura"
        if EnvGet("CLASE_CAPTURA_DATA") != ""
            this.data := EnvGet("CLASE_CAPTURA_DATA")
        DirCreate(this.data)
        this.config := this.data "\ajustes.ini"
        this.python := A_ScriptDir "\.venv\Scripts\python.exe"
        this.job := 0, this.project := "", this.source := "", this.state := "idle", this.starting := false
        this.folded := true, this.mainShown := false, this.iconReady := false
        this.settings := 0, this.review := 0, this.rows := [], this.selected := 0, this.aiWindow := 0
        this.pendingAI := false
        this.dirty := false, this.loading := false, this.buttons := Map(), this.requestStop := false
        this.windows := Map(), this.sizes := Map(), this.recordButtonsVisible := false, this.needsModel := false
        this.pendingFiles := [], this.autoQueue := false, this.queueErrors := []
        this.lastMessage := "Graba una reunión o arrastra aquí un archivo."
        this.cfg := Map("output", A_MyDocuments "\Clase Captura", "model", "small", "device", "auto",
            "language", "auto", "audio", "both", "screen", "0", "fps", "20", "limit", "120",
            "mic_id", "", "system_id", "", "ollama", "", "monitor", "1", "region", "",
            "context", "", "vocabulary", "", "anchor", "1", "vad", "1")
        for key, value in this.cfg
            this.cfg[key] := IniRead(this.config, "ajustes", key, value)
        if IniRead(this.config, "interfaz", "audio_v2", "0") != "1" {
            this.cfg["screen"] := "0"
            IniWrite("0", this.config, "ajustes", "screen")
            IniWrite("1", this.config, "interfaz", "audio_v2")
        }
        lastProject := IniRead(this.config, "sesion", "project", "")
        lastSource := IniRead(this.config, "sesion", "source", "")
        if lastProject != "" && FileExist(lastProject "\proyecto.json")
            this.project := lastProject
        if FileExist(lastSource)
            this.source := lastSource
        this.Build()
        this.hitTester := ObjBindMethod(this, "HitTest")
        OnMessage(0x84, this.hitTester)
        this.pointerCallback := ObjBindMethod(this, "DockPointer")
        OnMessage(0x201, this.pointerCallback)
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
        try DllCall("dwmapi\DwmSetWindowAttribute", "ptr", g.Hwnd, "uint", 20, "int*", 1, "uint", 4)
    }

    ThemeControls(g) {
        for hwnd, control in g {
            if control.Type = "DropDownList" || control.Type = "DDL" || control.Type = "ComboBox" {
                try DllCall("uxtheme\SetWindowTheme", "ptr", hwnd, "str", "DarkMode_CFD", "ptr", 0)
            } else if control.Type = "ListView" {
                try DllCall("uxtheme\SetWindowTheme", "ptr", hwnd, "str", "DarkMode_Explorer", "ptr", 0)
            }
        }
    }

    Build() {
        g := Gui("-Caption +Border +Resize +AlwaysOnTop +E0x40000", "Captura")
        this.main := g
        this.Dark(g)
        title := g.AddText("x20 y17 w288 h28 +0x100 BackgroundTrans", "CAPTURA")
        this.mainTitle := title
        title.SetFont("s13 bold")
        title.OnEvent("Click", (*) => this.Drag(g))
        this.settingsButton := this.Button(g, "Ajustes", "settings", 318, 12, 76, 34, (*) => this.OpenSettings())
        this.foldButton := this.Button(g, "−", "", 402, 12, 38, 34, (*) => this.Plegar())
        this.subtitle := g.AddText("x20 y52 w420 h22 cAAAAAA", "Audio local · arrastra un archivo aquí")
        this.recordButton := this.Button(g, "Grabar audio", "mic", 20, 88, 202, 56, (*) => this.Grabar(), "FF0033")
        this.importButton := this.Button(g, "Abrir archivo", "folder", 234, 88, 206, 56, (*) => this.Importar())
        this.transcribeButton := this.Button(g, "Transcribir", "wave", 20, 156, 202, 56, (*) => this.Transcribir(), "3F1A23")
        this.reviewButton := this.Button(g, "Revisar texto", "text", 234, 156, 206, 56, (*) => this.Revisar())
        this.fileLabel := g.AddText("x20 y228 w420 h22 cAAAAAA", "Ningún archivo seleccionado")
        this.message := g.AddEdit("x20 y260 w420 h52 ReadOnly Multi -Tabstop +VScroll Background0F0F0F -E0x200", this.lastMessage)
        this.progress := g.AddProgress("x20 y322 w420 h4 cFF0033 Background272727 Range0-100", 0)
        this.clock := g.AddText("x20 y340 w200 h24 cAAAAAA", "Listo · procesamiento local")
        this.cancelButton := this.Button(g, "Cancelar", "", 338, 334, 102, 32, (*) => this.Cancelar())
        this.modelButton := this.Button(g, "Descargar modelo", "", 270, 334, 170, 32, (*) => this.DownloadMissingModel(), "3F1A23")
        this.modelButton.Visible := false
        this.bottomButtons := [this.Button(g, "Mis archivos", "folder", 20, 384, 135, 36, (*) => this.OpenFolder()),
            this.Button(g, "Cola / proyectos", "", 165, 384, 135, 36, (*) => this.QueueMenu()),
            this.Button(g, "Salir", "", 310, 384, 130, 36, (*) => this.Salir())]
        g.OnEvent("Close", (*) => this.Plegar())
        g.OnEvent("Escape", (*) => this.Plegar())
        g.OnEvent("DropFiles", (guiObj, ctrl, files, x, y) => this.DropFiles(files))
        MonitorGetWorkArea(MonitorGetPrimary(), &left, &top, &right, &bottom)
        x := IniRead(this.config, "ventana", "x", right - 500)
        y := IniRead(this.config, "ventana", "y", bottom - 500)
        this.RegisterWindow(g, "main", 360, 380, 460, 460)
        small := Gui("-Caption +AlwaysOnTop +ToolWindow", "Captura · micrófono")
        if EnvGet("CLASE_CAPTURA_TEST_UI") = "1"
            small.Opt("-ToolWindow +E0x40000")
        this.bubble := small
        this.Dark(small)
        this.mic := small.AddText("x0 y0 w32 h32 +0xE +0x100")
        this.mic.OnEvent("ContextMenu", (*) => this.DockMenu())
        small.OnEvent("DropFiles", (guiObj, ctrl, files, x, y) => this.DropFiles(files))
        small.OnEvent("Close", (*) => this.Salir())
        this.micBitmap := 0, this.micState := ""
        this.PaintMic("idle")
    }

    ShowStartup() {
        this.ShowIcon(true)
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
            x := IniRead(this.config, "icono", "x", r-Round(40*A_ScreenDPI/96))
            y := IniRead(this.config, "icono", "y", (t+b)/2)
            this.iconFree := IniRead(this.config, "icono", "libre", "0") = "1"
        } else
            this.WindowRect(this.bubble, &x, &y, &w, &h)
        this.Place(this.bubble, x, y, 32, 32)
        this.iconReady := true
        this.SnapIcon(this.cfg["anchor"] = "1" && !this.iconFree)
        this.bubble.Show("NoActivate")
        this.WindowRect(this.bubble, &x, &y, &w, &h)
        region := DllCall("CreateRoundRectRgn", "int", 0, "int", 0, "int", w+1, "int", h+1,
            "int", Round(14*A_ScreenDPI/96), "int", Round(14*A_ScreenDPI/96), "ptr")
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
        if Abs(endX-mouseX)+Abs(endY-mouseY) < 5
            this.ShowMain()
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
        options.Add("Ajustes", (*) => this.OpenSettings())
        options.Add("Salir", (*) => this.Salir())
        options.Show()
    }

    PaintMic(state) {
        if this.micState = state
            return
        this.micState := state
        scale := A_ScreenDPI/96, size := Round(32*scale), big := size*3
        screen := DllCall("GetDC", "ptr", 0, "ptr")
        dc := DllCall("CreateCompatibleDC", "ptr", screen, "ptr")
        bitmap := DllCall("CreateCompatibleBitmap", "ptr", screen, "int", big, "int", big, "ptr")
        old := DllCall("SelectObject", "ptr", dc, "ptr", bitmap, "ptr")
        brush := DllCall("CreateSolidBrush", "uint", this.Color("212121"), "ptr")
        rect := Buffer(16,0), NumPut("int",big,"int",big,rect,8)
        DllCall("FillRect", "ptr",dc,"ptr",rect,"ptr",brush)
        DllCall("DeleteObject","ptr",brush)
        s := 3*scale*32/56
        this.DrawMic(dc, 28*s, 26*s, s, "F1F1F1")
        if state != "idle" {
            brush := DllCall("CreateSolidBrush", "uint", this.Color(state = "recording" ? "FF0033" : "AAAAAA"), "ptr")
            oldBrush := DllCall("SelectObject","ptr",dc,"ptr",brush,"ptr")
            DllCall("Ellipse","ptr",dc,"int",Round(39*s),"int",Round(39*s),"int",Round(47*s),"int",Round(47*s))
            DllCall("SelectObject","ptr",dc,"ptr",oldBrush)
            DllCall("DeleteObject","ptr",brush)
        }
        small := DllCall("CreateCompatibleDC","ptr",screen,"ptr")
        reduced := DllCall("CreateCompatibleBitmap","ptr",screen,"int",size,"int",size,"ptr")
        oldSmall := DllCall("SelectObject","ptr",small,"ptr",reduced,"ptr")
        DllCall("SetStretchBltMode","ptr",small,"int",4)
        DllCall("StretchBlt","ptr",small,"int",0,"int",0,"int",size,"int",size,"ptr",dc,"int",0,"int",0,"int",big,"int",big,"uint",0xCC0020)
        DllCall("SelectObject","ptr",small,"ptr",oldSmall)
        DllCall("DeleteDC","ptr",small)
        DllCall("SelectObject","ptr",dc,"ptr",old)
        DllCall("DeleteObject","ptr",bitmap)
        DllCall("DeleteDC","ptr",dc)
        DllCall("ReleaseDC","ptr",0,"ptr",screen)
        previous := SendMessage(0x172,0,reduced,this.mic)
        if previous
            DllCall("DeleteObject","ptr",previous)
        this.micBitmap := reduced
    }

    DrawMic(dc, x, y, scale, color) {
        pen := DllCall("CreatePen","int",0,"int",Max(1,Round(2*scale)),"uint",this.Color(color),"ptr")
        oldPen := DllCall("SelectObject","ptr",dc,"ptr",pen,"ptr")
        oldBrush := DllCall("SelectObject","ptr",dc,"ptr",DllCall("GetStockObject","int",5,"ptr"),"ptr")
        DllCall("RoundRect","ptr",dc,"int",Round(x-5*scale),"int",Round(y-13*scale),"int",Round(x+5*scale),"int",Round(y+4*scale),"int",Round(10*scale),"int",Round(10*scale))
        DllCall("Arc","ptr",dc,"int",Round(x-10*scale),"int",Round(y-8*scale),"int",Round(x+10*scale),"int",Round(y+11*scale),"int",Round(x-10*scale),"int",Round(y),"int",Round(x+10*scale),"int",Round(y))
        this.Line(dc,Round(x),Round(y+11*scale),Round(x),Round(y+17*scale))
        this.Line(dc,Round(x-6*scale),Round(y+17*scale),Round(x+6*scale),Round(y+17*scale))
        DllCall("SelectObject","ptr",dc,"ptr",oldBrush)
        DllCall("SelectObject","ptr",dc,"ptr",oldPen)
        DllCall("DeleteObject","ptr",pen)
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
        margin := 16, inner := width-32, gap := 12, col := (inner-gap)/2
        buttonH := Max(42, Min(64, (height-328)/2))
        this.mainTitle.Move(margin, 17, width-170, 28)
        this.MoveControl(this.settingsButton, width-138, 12, 76, 34)
        this.MoveControl(this.foldButton, width-54, 12, 38, 34)
        this.subtitle.Move(margin, 52, inner, 22)
        this.MoveControl(this.recordButton, margin, 86, col, buttonH)
        this.MoveControl(this.importButton, margin+col+gap, 86, col, buttonH)
        this.MoveControl(this.transcribeButton, margin, 98+buttonH, col, buttonH)
        this.MoveControl(this.reviewButton, margin+col+gap, 98+buttonH, col, buttonH)
        pathY := 110+2*buttonH
        this.fileLabel.Move(margin, pathY, inner, 22)
        messageY := pathY+30, progressY := height-112
        this.message.Move(margin, messageY, inner, Max(36, progressY-messageY-10))
        this.progress.Move(margin, progressY, inner, 4)
        this.clock.Move(margin, height-88, Max(90, inner-180), 24)
        this.MoveControl(this.cancelButton, width-118, height-94, 102, 32)
        this.MoveControl(this.modelButton, width-186, height-94, 170, 32)
        bottomWidth := (inner-20)/3
        for i, control in this.bottomButtons
            this.MoveControl(control, margin+(i-1)*(bottomWidth+10), height-50, bottomWidth, 34)
    }

    RecordControls(show) {
        this.recordButtonsVisible := show
        this.PaintMic(show ? "recording" : "idle")
    }

    CaptureSettingsLayout(g) {
        this.settingsLayout := []
        for hwnd, control in g {
            control.GetPos(&x, &y, &w, &h)
            this.settingsLayout.Push({control: control, x: x, y: y, w: w, h: h})
        }
    }

    ResizeSettings(width, height) {
        sx := width/590, sy := height/780
        for item in this.settingsLayout {
            h := Max(item.h, item.h*sy)
            this.MoveControl(item.control, item.x*sx, item.y*sy, item.w*sx, h)
        }
    }

    WindowRect(g, &x, &y, &w, &h) {
        rect := Buffer(16, 0)
        if !DllCall("GetWindowRect", "ptr", g.Hwnd, "ptr", rect)
            throw Error("No se pudo obtener la posición de la ventana.")
        x := NumGet(rect, 0, "int"), y := NumGet(rect, 4, "int")
        w := NumGet(rect, 8, "int")-x, h := NumGet(rect, 12, "int")-y
    }

    Place(g, x, y, w, h) {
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
        g.Show(Format("x{} y{} w{} h{}", Round(x), Round(y), w, h))
        ; Con +Resize el marco también cuenta para mantener el borde visible.
        this.WindowRect(g, &actualX, &actualY, &outerW, &outerH)
        WinMove(Max(l,Min(actualX,r-outerW)), Max(t,Min(actualY,b-outerH)), , , "ahk_id " g.Hwnd)
    }

    Drag(g) {
        DllCall("ReleaseCapture")
        SendMessage(0xA1, 2, 0, , "ahk_id " g.Hwnd)
    }

    Button(g, text, icon, x, y, width, height, callback, color := "272727") {
        ctrl := g.AddText(Format("x{} y{} w{} h{} +0xE +0x100", x, y, width, height))
        data := {text: text, icon: icon, width: width, height: height, color: color, bitmap: 0, gui: g.Hwnd}
        this.buttons[ctrl.Hwnd] := data
        this.PaintButton(ctrl, text)
        ctrl.OnEvent("Click", callback)
        return ctrl
    }

    PaintButton(ctrl, text) {
        d := this.buttons[ctrl.Hwnd], d.text := text
        s := A_ScreenDPI / 96, w := Round(d.width * s), h := Round(d.height * s)
        screen := DllCall("GetDC", "ptr", 0, "ptr")
        dc := DllCall("CreateCompatibleDC", "ptr", screen, "ptr")
        bmp := DllCall("CreateCompatibleBitmap", "ptr", screen, "int", w, "int", h, "ptr")
        oldBitmap := DllCall("SelectObject", "ptr", dc, "ptr", bmp, "ptr")
        base := this.Color("0F0F0F"), fill := this.Color(d.color)
        brush := DllCall("CreateSolidBrush", "uint", base, "ptr")
        rect := Buffer(16, 0), NumPut("int", w, "int", h, rect, 8)
        DllCall("FillRect", "ptr", dc, "ptr", rect, "ptr", brush)
        DllCall("DeleteObject", "ptr", brush)
        brush := DllCall("CreateSolidBrush", "uint", fill, "ptr")
        pen := DllCall("CreatePen", "int", 0, "int", 1, "uint", fill, "ptr")
        oldBrush := DllCall("SelectObject", "ptr", dc, "ptr", brush, "ptr")
        oldPen := DllCall("SelectObject", "ptr", dc, "ptr", pen, "ptr")
        DllCall("RoundRect", "ptr", dc, "int", 0, "int", 0, "int", w, "int", h, "int", Round(14*s), "int", Round(14*s))
        DllCall("SelectObject", "ptr", dc, "ptr", oldPen)
        DllCall("DeleteObject", "ptr", pen)
        ink := this.Color("F1F1F1")
        pen := DllCall("CreatePen", "int", 0, "int", Max(1, Round(1.6*s)), "uint", ink, "ptr")
        DllCall("SelectObject", "ptr", dc, "ptr", pen)
        DllCall("SelectObject", "ptr", dc, "ptr", DllCall("GetStockObject", "int", 5, "ptr"))
        ix := Round(18*s), iy := Round(h/2), radius := Round(6*s)
        if d.icon = "mic" {
            this.DrawMic(dc, ix, iy-2*s, .6*s, "F1F1F1")
        } else if d.icon = "record" {
            red := DllCall("CreateSolidBrush", "uint", this.Color("FF0033"), "ptr")
            DllCall("SelectObject", "ptr", dc, "ptr", red)
            DllCall("Ellipse", "ptr", dc, "int", ix-radius, "int", iy-radius, "int", ix+radius, "int", iy+radius)
            DllCall("SelectObject", "ptr", dc, "ptr", brush)
            DllCall("DeleteObject", "ptr", red)
        } else if d.icon = "folder" {
            DllCall("Rectangle", "ptr", dc, "int", ix-radius, "int", iy-radius+2, "int", ix+radius+2, "int", iy+radius)
            this.Line(dc, ix-radius, iy-radius+2, ix-radius, iy-radius-2)
            this.Line(dc, ix-radius, iy-radius-2, ix+1, iy-radius-2)
        } else if d.icon = "wave" {
            Loop 5 {
                dx := ix + Round((A_Index-3)*3*s), dy := Round((Mod(A_Index,2) ? 4 : 9)*s)
                this.Line(dc, dx, iy-dy, dx, iy+dy)
            }
        } else if d.icon = "text" {
            Loop 3
                this.Line(dc, ix-radius, iy+Round((A_Index-2)*5*s), ix+radius, iy+Round((A_Index-2)*5*s))
        }
        DllCall("SelectObject", "ptr", dc, "ptr", oldPen)
        DllCall("DeleteObject", "ptr", pen)
        DllCall("SelectObject", "ptr", dc, "ptr", oldBrush)
        DllCall("DeleteObject", "ptr", brush)
        font := DllCall("CreateFontW", "int", -Round(13*s), "int", 0, "int", 0, "int", 0, "int", 500,
            "uint", 0, "uint", 0, "uint", 0, "uint", 1, "uint", 0, "uint", 0, "uint", 5, "uint", 0, "str", "Segoe UI", "ptr")
        oldFont := DllCall("SelectObject", "ptr", dc, "ptr", font, "ptr")
        DllCall("SetBkMode", "ptr", dc, "int", 1)
        DllCall("SetTextColor", "ptr", dc, "uint", ink)
        NumPut("int", d.icon = "" ? 0 : Round(30*s), rect, 0)
        DllCall("DrawTextW", "ptr", dc, "str", text, "int", -1, "ptr", rect, "uint", 0x25)
        DllCall("SelectObject", "ptr", dc, "ptr", oldFont)
        DllCall("DeleteObject", "ptr", font)
        DllCall("SelectObject", "ptr", dc, "ptr", oldBitmap)
        DllCall("DeleteDC", "ptr", dc)
        DllCall("ReleaseDC", "ptr", 0, "ptr", screen)
        previous := SendMessage(0x172, 0, bmp, ctrl)
        if previous
            DllCall("DeleteObject", "ptr", previous)
        d.bitmap := bmp
    }

    Line(dc, x1, y1, x2, y2) {
        DllCall("MoveToEx", "ptr", dc, "int", x1, "int", y1, "ptr", 0)
        DllCall("LineTo", "ptr", dc, "int", x2, "int", y2)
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
        tray.Add("Ajustes", (*) => this.OpenSettings())
        tray.Add("Ver estado completo", (*) => MsgBox(this.lastMessage, "Estado de Captura", "4096"))
        tray.Add("Salir", (*) => this.Salir())
        tray.Default := "Mostrar Captura"
    }

    ShowMain(center := false) {
        if !this.folded && this.mainShown && !center {
            this.main.Show()
            WinActivate("ahk_id " this.main.Hwnd)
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
            this.main.Restore()
        if center {
            MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
            scale := A_ScreenDPI/96
            x := l+Max(0,(r-l-this.sizes["main"].w*scale)/2)
            y := t+Max(0,(b-t-this.sizes["main"].h*scale)/2)
        }
        this.Place(this.main, x, y, this.sizes["main"].w, this.sizes["main"].h)
        this.mainShown := true
        WinActivate("ahk_id " this.main.Hwnd)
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
        this.ShowIcon()
    }

    Busy() {
        if this.starting || IsObject(this.job) {
            this.Tell("Termina o cancela la operación actual primero.")
            return true
        }
        return false
    }

    Tell(text) {
        this.lastMessage := text
        this.message.Value := text
    }

    UpdateSourceLabel() {
        title := this.project != "" ? IniRead(this.project "\proyecto.ini", "estado", "title", "") : ""
        if title = ""
            SplitPath(this.source, &title)
        this.fileLabel.Text := title = "" ? "Ningún archivo seleccionado" : title
    }

    SetModelHelp(needed) {
        this.needsModel := needed
        this.modelButton.Visible := needed
        this.cancelButton.Visible := !needed
    }

    DownloadMissingModel() {
        if this.Busy()
            return
        if MsgBox("Se descargará el modelo «" this.cfg["model"] "» desde Hugging Face. Necesita internet y puede ocupar varios GB. Después vuelve a pulsar Transcribir. ¿Continuar?", "Descargar modelo", "YesNo Icon?") = "Yes"
            this.StartJob("download")
    }

    Importar(path := "") {
        if this.Busy()
            return false
        if path = "" {
            this.main.Opt("+OwnDialogs")
            path := FileSelect("M3", , "Abrir audio o vídeo · se conservará sólo el audio", "Medios (*.mp4;*.mkv;*.mov;*.avi;*.webm;*.m4v;*.mpeg;*.mpg;*.mts;*.m2ts;*.ts;*.wmv;*.flv;*.3gp;*.mxf;*.mp3;*.wav;*.m4a;*.aac;*.flac;*.ogg;*.opus;*.wma;*.aif;*.aiff;*.amr;*.m4b;*.mp2;*.ac3;*.caf;*.weba)")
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
        SplitPath(path, &name)
        this.fileLabel.Text := name
        this.Tell("Archivo abierto. Pulsa Transcribir para crear su proyecto.")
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
        if IsObject(this.job) {
            for path in valid
                this.pendingFiles.Push(path)
            if this.job.action = "transcribe"
                this.autoQueue := true
        } else {
            if !this.Importar(valid.RemoveAt(1))
                return
            this.pendingFiles := []
            for path in valid
                this.pendingFiles.Push(path)
        }
        this.UpdateQueue()
        if this.pendingFiles.Length
            this.Tell(this.pendingFiles.Length " archivos más en cola. Se procesarán uno por uno al transcribir.")
    }

    UpdateQueue() {
        this.PaintButton(this.bottomButtons[2], this.pendingFiles.Length ? "Cola: " this.pendingFiles.Length : "Cola / proyectos")
    }

    QueueMenu() {
        options := Menu()
        options.Add("Abrir un proyecto…", (*) => this.OpenProject())
        if this.pendingFiles.Length {
            options.Add("Transcribir la cola", (*) => this.Transcribir())
            options.Add("Ver archivos pendientes", (*) => this.ShowQueue())
        }
        options.Show()
    }

    ShowQueue() {
        text := ""
        for path in this.pendingFiles
            text .= path "`n"
        MsgBox(text = "" ? "La cola está vacía." : text, "Archivos pendientes", "4096")
    }

    NextQueued() {
        if !this.pendingFiles.Length {
            this.autoQueue := false
            if this.queueErrors.Length {
                text := "Algunos archivos no se pudieron transcribir:`n"
                for errorText in this.queueErrors
                    text .= errorText "`n"
                this.Tell(text)
            }
            return false
        }
        this.CloseReview()
        this.project := "", this.source := this.pendingFiles.RemoveAt(1)
        this.UpdateSourceLabel()
        this.UpdateQueue()
        this.StartJob("transcribe")
        return true
    }

    OpenProject() {
        if this.Busy() || !this.CanLeaveReview()
            return
        this.main.Opt("+OwnDialogs")
        folder := DirSelect(, 0, "Selecciona la carpeta de un proyecto")
        if folder = ""
            return
        if !FileExist(folder "\proyecto.ini") {
            this.Tell("Esa carpeta no contiene un proyecto terminado de Clase Captura.")
            return
        }
        this.CloseReview()
        this.project := folder, this.source := IniRead(folder "\proyecto.ini", "estado", "source", "")
        this.UpdateSourceLabel()
        this.Tell("Proyecto abierto. Puedes revisar la transcripción o crear notas.")
    }

    Grabar() {
        if IsObject(this.job) && this.job.action = "capture" {
            this.Detener()
            return
        }
        if this.Busy() || !this.CanLeaveReview()
            return
        if !this.Ready()
            return
        this.CloseReview()
        extra := Map()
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

    Transcribir() {
        if this.Busy()
            return
        if this.source = "" {
            this.Importar()
            return
        }
        if this.project != "" && FileExist(this.project "\transcripcion.json") {
            if this.pendingFiles.Length {
                this.autoQueue := true, this.queueErrors := []
                this.NextQueued()
                return
            }
            this.Tell("Ya existe una transcripción. Usa Revisar texto; vuelve a abrir el archivo si quieres otra versión.")
            return
        }
        this.autoQueue := this.pendingFiles.Length > 0, this.queueErrors := []
        this.StartJob("transcribe")
    }

    Ready() {
        if FileExist(this.python)
            return true
        MsgBox("Primero ejecuta Instalar.ps1 para preparar Python y las dependencias. Las instrucciones están en README.md.", "Preparación", "Iconi")
        return false
    }

    StartJob(action, extra := 0, edits := "") {
        if this.Busy() || !this.Ready()
            return false
        this.starting := true
        try {
            dir := this.data "\trabajos\" FormatTime(, "yyyyMMdd-HHmmss") "-" A_TickCount
            DirCreate(dir)
            request := dir "\peticion.ini"
            FileOpen(request, "w", "UTF-16").Close()
            fields := this.cfg.Clone()
            fields["action"] := action, fields["project"] := this.project, fields["source"] := this.source
            if IsObject(extra)
                for key, value in extra
                    fields[key] := value
            for key, value in fields
                IniWrite(value, request, "trabajo", key)
            if action = "save"
                FileOpen(dir "\edicion.tsv", "w", "UTF-8").Write(edits)
            FileOpen(dir "\latido", "w").Close()
            command := '"' this.python '" "' A_ScriptDir '\motor.py" "' request '"'
            Run(command, A_ScriptDir, "Hide", &workerPid)
            this.job := {dir: dir, pid: workerPid, action: action, started: A_TickCount, cancelled: 0}
            this.SetModelHelp(false)
            if action = "save" && IsObject(this.review)
                this.editor.Enabled := false, this.lv.Enabled := false
            this.requestStop := false, this.state := "working"
            this.PaintMic("working")
            this.Tell("Preparando…")
            if action = "capture" {
                this.PaintButton(this.recordButton, "Detener")
                this.RecordControls(true)
                if !this.folded
                    this.Plegar()
            }
            return true
        } catch as err {
            this.Tell("No se pudo iniciar: " err.Message)
            return false
        } finally {
            this.starting := false
        }
    }

    Poll() {
        if !IsObject(this.job)
            return
        job := this.job
        try FileOpen(job.dir "\latido", "w").Close()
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
        level := IniRead(path, "estado", "level", "0")
        this.clock.Text := (status = "recording" ? "Audio " level "% · " : "En proceso · ") clock
        this.PaintMic(status = "recording" ? "recording" : "working")
        A_IconTip := "Captura · " clock " · " message
        project := IniRead(path, "estado", "project", "")
        if project != ""
            this.project := project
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
            this.PaintButton(this.recordButton, "Grabar audio")
            this.RecordControls(false)
            this.clock.Text := "Listo · procesamiento local"
            if status != "done" && status != "error" && status != "cancelled"
                message := "El motor se cerró sin confirmar el resultado. Abre Mis archivos para revisar los parciales."
            warning := IniRead(path, "estado", "warning", "")
            this.Tell(message (warning != "" ? "`n" warning : ""))
            this.SetModelHelp(IniRead(path, "estado", "code", "") = "model_missing")
            source := IniRead(path, "estado", "source", "")
            if source != ""
                this.source := source
            IniWrite(this.project, this.config, "sesion", "project")
            IniWrite(this.source, this.config, "sesion", "source")
            this.UpdateSourceLabel()
            if status = "done" && job.action = "save" {
                this.dirty := false
                if IsObject(this.review)
                    this.review.Title := "Transcripción · guardada"
            }
            if status = "done" && job.action = "inspect"
                this.OpenSettings()
            if job.action = "transcribe" && this.autoQueue {
                if status != "done"
                    this.queueErrors.Push(this.source ": " message)
                if status != "cancelled" && IniRead(path, "estado", "code", "") != "model_missing" && this.NextQueued()
                    return
                this.autoQueue := false
            }
            if status = "done" && (job.action = "transcribe" || job.action = "apply_polish") {
                this.CloseReview()
                if !this.folded
                    this.Revisar()
            }
            if status = "done" && job.action = "polish" {
                if this.folded
                    this.pendingAI := true
                else
                    this.ShowAIReview()
            }
            if status = "error"
                TrayTip(message, "Captura · operación fallida", 3)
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
            if IsObject(this.job) {
                this.settings.Show()
                return
            }
            this.SaveSizes()
            this.DestroyGui(this.settings)
        }
        g := Gui("+AlwaysOnTop +Resize +Owner" this.main.Hwnd, "Captura · ajustes")
        this.settings := g, this.fields := Map()
        this.Dark(g)
        g.AddText("x20 y16 w570 h30", "Grabación y transcripción local").SetFont("s14 bold")
        g.AddText("x20 y58 w160", "Fuentes de audio")
        audio := g.AddDropDownList("x190 y54 w380 Choose1", ["Equipo + micrófono", "Sólo audio del equipo", "Sólo micrófono", "Sin audio"])
        audio.Choose(Map("both",1,"system",2,"mic",3,"none",4).Get(this.cfg["audio"],1))
        this.fields["audio"] := audio
        g.AddText("x20 y98 w160", "Micrófono")
        this.DeviceDrop(g, "mic_id", "microfonos", 94)
        g.AddText("x20 y138 w160", "Salida que se grabará")
        this.DeviceDrop(g, "system_id", "salidas", 134)
        screen := g.AddCheckbox("x20 y178 w220 Checked" this.cfg["screen"], "Grabar pantalla también")
        this.fields["screen"] := screen
        names := []
        Loop MonitorGetCount()
            names.Push("Pantalla " A_Index)
        monitor := g.AddDropDownList("x250 y174 w160 Choose1", names)
        try monitor.Choose(Min(Integer(this.cfg["monitor"]), names.Length))
        this.fields["monitor"] := monitor
        this.Button(g, "Región…", "", 430, 174, 140, 30, (*) => this.ChooseRegion())
        this.regionLabel := g.AddText("x20 y216 w550 h24 cAAAAAA", this.cfg["region"] = "" ? "Captura: pantalla completa" : "Región: " this.cfg["region"])
        this.Button(g, "Pantalla completa", "", 20, 246, 180, 30, (*) => this.ClearRegion())
        g.AddText("x225 y252 w40", "FPS")
        fps := g.AddDropDownList("x267 y246 w86 Choose2", ["15", "20", "30"])
        fps.Choose(this.cfg["fps"] = "15" ? 1 : this.cfg["fps"] = "30" ? 3 : 2), this.fields["fps"] := fps
        g.AddText("x370 y252 w105", "Límite (min)")
        this.fields["limit"] := g.AddEdit("x484 y246 w86 Number Background272727", this.cfg["limit"])
        g.AddText("x20 y297 w160", "Modelo de voz")
        models := ["tiny", "base", "small", "medium", "large-v3-turbo", "large-v3"]
        model := g.AddDropDownList("x190 y292 w220 Choose3", models)
        for i, value in models
            if value = this.cfg["model"]
                model.Choose(i)
        this.fields["model"] := model
        this.Button(g, "Descargar", "", 430, 292, 140, 30, (*) => this.DownloadModel())
        g.AddText("x20 y338 w160", "Procesamiento")
        device := g.AddDropDownList("x190 y332 w380 Choose1", ["NVIDIA; si falla, CPU", "Sólo CPU", "Sólo NVIDIA"])
        device.Choose(Map("auto",1,"cpu",2,"cuda",3).Get(this.cfg["device"],1)), this.fields["device"] := device
        g.AddText("x20 y378 w160", "Idioma")
        language := g.AddDropDownList("x190 y372 w380 Choose1", ["Detectar automáticamente", "Español", "Inglés"])
        language.Choose(Map("auto",1,"es",2,"en",3).Get(this.cfg["language"],1)), this.fields["language"] := language
        g.AddText("x20 y418 w160", "Modelo local de Ollama")
        available := ["Automático (local)"]
        for name in StrSplit(IniRead(this.data "\dispositivos.ini", "ollama", "models", ""), "|")
            if name != ""
                available.Push(name)
        ollama := g.AddComboBox("x190 y412 w265", available)
        ollama.Text := this.cfg["ollama"] = "" ? "Automático (local)" : this.cfg["ollama"], this.fields["ollama"] := ollama
        this.Button(g, "Abrir Ollama", "", 470, 412, 100, 30, (*) => this.OpenOllama())
        g.AddText("x20 y458 w160", "Carpeta de proyectos")
        this.fields["output"] := g.AddEdit("x190 y452 w380 Background272727", this.cfg["output"])
        g.AddText("x20 y498 w160", "Contexto / tema")
        this.fields["context"] := g.AddEdit("x190 y492 w380 Limit350 Background272727", this.cfg["context"])
        g.AddText("x20 y538 w160", "Glosario / nombres")
        this.fields["vocabulary"] := g.AddEdit("x190 y532 w380 Limit650 Background272727", this.cfg["vocabulary"])
        this.fields["anchor"] := g.AddCheckbox("x20 y578 w550 Checked" this.cfg["anchor"], "Atraer el micrófono a los laterales al acercarlo")
        this.fields["vad"] := g.AddCheckbox("x20 y614 w550 Checked" this.cfg["vad"], "Filtrar silencios (reintentar si descarta demasiado audio)")
        g.AddText("x20 y652 w550 h48 cAAAAAA", "Para reuniones, usa el filtro de silencios. Para música o voz difícil puedes desactivarlo. La revisión con IA propone cambios; tú decides si aplicarlos.")
        this.Button(g, "Guardar y detectar fuentes", "", 20, 720, 268, 40, (*) => this.DetectDevices())
        this.Button(g, "Guardar", "", 306, 720, 126, 40, (*) => this.SaveSettings(true), "3F1A23")
        this.Button(g, "Cerrar", "", 444, 720, 126, 40, (*) => g.Hide())
        g.OnEvent("Close", (*) => g.Hide())
        this.ThemeControls(g)
        this.CaptureSettingsLayout(g)
        this.RegisterWindow(g, "settings", 480, 620, 590, 780)
        if this.folded
            this.bubble.GetPos(&x, &y)
        else
            this.main.GetPos(&x, &y)
        this.Place(g, x, y, this.sizes["settings"].w, this.sizes["settings"].h)
    }

    DeviceDrop(g, key, section, y) {
        list := ["Predeterminado de Windows"], ids := [""]
        file := this.data "\dispositivos.ini"
        count := Integer(IniRead(file, section, "count", "0"))
        Loop count {
            list.Push(IniRead(file, section, "name" A_Index, "Dispositivo " A_Index))
            ids.Push(IniRead(file, section, "id" A_Index, ""))
        }
        control := g.AddDropDownList("x190 y" y " w380 Choose1", list)
        for i, value in ids
            if value = this.cfg[key]
                control.Choose(i)
        this.fields[key] := {control: control, ids: ids}
    }

    SaveSettings(hide := false) {
        if !IsObject(this.settings)
            return false
        if IsObject(this.job) {
            this.Tell("Espera a que termine la operación antes de cambiar los ajustes.")
            return false
        }
        try {
            f := this.fields
            limit := Integer(f["limit"].Value)
            if limit < 1 || limit > 240
                throw Error("El límite debe estar entre 1 y 240 minutos.")
            output := Trim(f["output"].Value)
            if !RegExMatch(output, "i)^(?:[a-z]:\\|\\\\)") || InStr(output, '"')
                throw Error("Escribe una ruta absoluta válida para los proyectos.")
            this.cfg["output"] := output, this.cfg["limit"] := limit
            this.cfg["audio"] := ["both","system","mic","none"][f["audio"].Value]
            this.cfg["device"] := ["auto","cpu","cuda"][f["device"].Value]
            this.cfg["language"] := ["auto","es","en"][f["language"].Value]
            this.cfg["screen"] := f["screen"].Value, this.cfg["monitor"] := f["monitor"].Value
            this.cfg["model"] := f["model"].Text, this.cfg["fps"] := f["fps"].Text
            this.cfg["ollama"] := Trim(f["ollama"].Text)
            if this.cfg["ollama"] = "Automático (local)"
                this.cfg["ollama"] := ""
            this.cfg["context"] := Trim(f["context"].Value)
            this.cfg["vocabulary"] := Trim(f["vocabulary"].Value)
            this.cfg["anchor"] := f["anchor"].Value
            this.cfg["vad"] := f["vad"].Value
            for key in ["mic_id", "system_id"]
                this.cfg[key] := f[key].ids[f[key].control.Value]
            this.Persist()
            if hide
                this.settings.Hide()
            this.Tell("Ajustes guardados.")
            return true
        } catch as err {
            MsgBox(err.Message, "Ajustes", "Icon!")
            return false
        }
    }

    Persist() {
        for key, value in this.cfg
            IniWrite(value, this.config, "ajustes", key)
    }

    DownloadModel() {
        if this.SaveSettings() && MsgBox("Se descargará el modelo " this.cfg["model"] " desde Hugging Face. Puede ocupar varios GB. ¿Continuar?", "Descargar modelo", "YesNo Icon?") = "Yes"
            this.StartJob("download")
    }

    DetectDevices() {
        if this.SaveSettings()
            this.StartJob("inspect")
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
        this.settings.Hide(), this.main.Hide(), this.bubble.Hide()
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
                this.cfg["region"] := Format("{},{},{},{}",Min(x,endX),Min(y,endY),Abs(x-endX),Abs(y-endY))
                this.Persist()
                this.regionLabel.Text := "Región: " this.cfg["region"]
            }
        } finally {
            ToolTip(), outline.Destroy(), overlay.Destroy()
            if this.folded
                this.bubble.Show()
            else
                this.main.Show()
            this.settings.Show()
        }
    }

    Revisar() {
        if this.Busy()
            return
        if this.project = "" || !FileExist(this.project "\segmentos.tsv") {
            this.Tell("Primero transcribe una grabación o abre un proyecto.")
            return
        }
        if IsObject(this.review) {
            this.review.Show()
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
        this.lv := g.AddListView("x16 y16 w788 h290 -Multi Background181818 cF1F1F1", ["Tiempo", "Texto"])
        for row in this.rows
            this.lv.Add(, this.Time(Floor(Number(row[1]))), row[3])
        this.lv.ModifyCol(1, 100), this.lv.ModifyCol(2, 650)
        this.lv.OnEvent("ItemSelect", (ctrl,row,selected) => this.SelectRow(row,selected))
        this.lv.OnEvent("DoubleClick", (ctrl,row) => this.FocusEditor(row))
        this.editor := g.AddEdit("x16 y320 w788 h110 Multi WantTab Background181818 cF1F1F1")
        this.editor.SetFont("s12", "Consolas")
        this.editor.OnEvent("Change", (*) => this.MarkDirty())
        this.reviewButtons := []
        for i, data in [["Escuchar 15 s",(*) => this.Listen()], ["Guardar edición",(*) => this.SaveReview()],
            ["Revisar con IA",(*) => this.Polish()], ["Crear notas",(*) => this.Notes()],
            ["Ver original",(*) => this.ViewOriginal()], ["Ver documento",(*) => this.ViewDocument()]] {
            this.reviewButtons.Push(this.Button(g, data[1], "", 16+(i-1)*160, 448, 148, 38, data[2]))
        }
        this.reviewHint := g.AddText("x16 y500 w788 h40 cAAAAAA", "Selecciona una frase para editarla. Doble clic lleva al editor. Guardar actualiza todos los formatos; los tiempos se conservan.")
        g.OnEvent("Close", (*) => this.HideReview())
        g.OnEvent("Escape", (*) => this.HideReview())
        this.ThemeControls(g)
        this.RegisterWindow(g, "review", 600, 460, 820, 550)
        this.main.GetPos(&x, &y)
        this.Place(g, x, y, this.sizes["review"].w, this.sizes["review"].h)
        if this.rows.Length {
            this.lv.Modify(1, "Select Focus")
            this.SelectRow(1, true)
        }
    }

    ResizeReview(minMax, width, height) {
        if minMax = -1 || !IsObject(this.reviewHint)
            return
        columns := width >= 1000 ? 6 : 3
        rows := Ceil(this.reviewButtons.Length/columns)
        listHeight := Max(140,height-210-rows*44)
        this.lv.Move(16,16,width-32,listHeight)
        this.editor.Move(16,listHeight+30,width-32,100)
        this.lv.ModifyCol(2, Max(180, width-148))
        for i, btn in this.reviewButtons {
            this.MoveControl(btn, 16+Mod(i-1,columns)*((width-32)/columns),height-52-rows*44+Floor((i-1)/columns)*44,(width-48)/columns,38)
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

    Notes() {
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
        if this.Busy()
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
        apply := this.Button(g, "Aplicar sugerencias", "", 16, 385, 280, 38, (*) => this.ApplyAI(), "3F1A23")
        close := this.Button(g, "Conservar texto actual", "", 310, 385, 280, 38, (*) => g.Hide())
        g.OnEvent("Size", (guiObj,mm,w,h) => this.ResizeAI(mm,w,h,title,hint,list,apply,close))
        g.OnEvent("Close", (*) => g.Hide())
        g.OnEvent("Escape", (*) => g.Hide())
        this.ThemeControls(g)
        g.Show("w912 h445")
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
        this.review := 0, this.dirty := false, this.selected := 0
    }

    Salir() {
        if IsObject(this.job) {
            if this.job.action = "capture"
                this.Detener()
            else
                this.Cancelar()
            this.Tell("Espera a que se guarden los archivos y vuelve a pulsar Salir.")
            return
        }
        if this.CanLeaveReview()
            ExitApp()
    }

    OnExit(*) {
        try this.SaveSizes()
        try IniWrite(this.project,this.config,"sesion","project")
        try IniWrite(this.source,this.config,"sesion","source")
        if IsObject(this.job) {
            try FileOpen(this.job.dir (this.job.action = "capture" ? "\detener" : "\cancelar"), "w").Close()
        }
        if !this.folded {
            this.main.GetPos(&x,&y)
            try IniWrite(x,this.config,"ventana","x")
            try IniWrite(y,this.config,"ventana","y")
        }
    }
}
