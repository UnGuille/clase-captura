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
        Captura.ShowMain()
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
        this.folded := false, this.settings := 0, this.review := 0, this.rows := [], this.selected := 0
        this.dirty := false, this.loading := false, this.buttons := Map(), this.requestStop := false
        this.windows := Map(), this.sizes := Map(), this.recordButtonsVisible := false, this.needsModel := false
        this.lastMessage := "Graba una clase o arrastra aquí un archivo."
        this.cfg := Map("output", A_MyDocuments "\Clase Captura", "model", "small", "device", "auto",
            "language", "es", "audio", "both", "screen", "1", "fps", "20", "limit", "120",
            "mic_id", "", "system_id", "", "ollama", "", "monitor", "1", "region", "")
        for key, value in this.cfg
            this.cfg[key] := IniRead(this.config, "ajustes", key, value)
        lastProject := IniRead(this.config, "sesion", "project", "")
        lastSource := IniRead(this.config, "sesion", "source", "")
        if lastProject != "" && FileExist(lastProject "\proyecto.json")
            this.project := lastProject
        if FileExist(lastSource)
            this.source := lastSource
        this.Build()
        this.hitTester := ObjBindMethod(this, "HitTest")
        OnMessage(0x84, this.hitTester)
        if this.source != ""
            this.fileLabel.Text := this.source
        this.Tray()
        this.poller := ObjBindMethod(this, "Poll")
        SetTimer(this.poller, 400)
        OnExit(ObjBindMethod(this, "OnExit"))
    }

    Dark(g) {
        g.BackColor := "101114"
        g.SetFont("s10 cE9EBF0", "Segoe UI")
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
        g := Gui("-Caption +Border +Resize +AlwaysOnTop +E0x40000", "Clase Captura")
        this.main := g
        this.Dark(g)
        title := g.AddText("x20 y17 w288 h28 +0x100 BackgroundTrans", "CLASE CAPTURA")
        this.mainTitle := title
        title.SetFont("s13 bold")
        title.OnEvent("Click", (*) => this.Drag(g))
        this.settingsButton := this.Button(g, "Ajustes", "settings", 318, 12, 76, 34, (*) => this.OpenSettings())
        this.foldButton := this.Button(g, "−", "", 402, 12, 38, 34, (*) => this.Plegar())
        this.subtitle := g.AddText("x20 y52 w420 h22 c8E96A8", "GRABA · TRANSCRIBE · CONSERVA")
        this.recordButton := this.Button(g, "Grabar", "record", 20, 88, 202, 56, (*) => this.Grabar(), "52222F")
        this.importButton := this.Button(g, "Abrir archivo", "folder", 234, 88, 206, 56, (*) => this.Importar())
        this.transcribeButton := this.Button(g, "Transcribir", "wave", 20, 156, 202, 56, (*) => this.Transcribir(), "213B52")
        this.reviewButton := this.Button(g, "Revisar texto", "text", 234, 156, 206, 56, (*) => this.Revisar())
        this.fileLabel := g.AddText("x20 y228 w420 h22 cAEB8CB", "Ningún archivo seleccionado")
        this.message := g.AddEdit("x20 y260 w420 h52 ReadOnly Multi -Tabstop +VScroll Background101114 -E0x200", this.lastMessage)
        this.progress := g.AddProgress("x20 y322 w420 h4 cFF526D Background272B33 Range0-100", 0)
        this.clock := g.AddText("x20 y340 w200 h24 c8E96A8", "Listo · procesamiento local")
        this.cancelButton := this.Button(g, "Cancelar", "", 338, 334, 102, 32, (*) => this.Cancelar())
        this.modelButton := this.Button(g, "Descargar modelo", "", 270, 334, 170, 32, (*) => this.DownloadMissingModel(), "213B52")
        this.modelButton.Visible := false
        this.bottomButtons := [this.Button(g, "Mis archivos", "folder", 20, 384, 135, 36, (*) => this.OpenFolder()),
            this.Button(g, "Abrir proyecto", "", 165, 384, 135, 36, (*) => this.OpenProject()),
            this.Button(g, "Salir", "", 310, 384, 130, 36, (*) => this.Salir())]
        g.OnEvent("Close", (*) => this.Plegar())
        g.OnEvent("Escape", (*) => this.Plegar())
        g.OnEvent("DropFiles", (guiObj, ctrl, files, x, y) => this.Importar(files[1]))
        MonitorGetWorkArea(MonitorGetPrimary(), &left, &top, &right, &bottom)
        x := IniRead(this.config, "ventana", "x", right - 500)
        y := IniRead(this.config, "ventana", "y", bottom - 500)
        this.RegisterWindow(g, "main", 360, 380, 460, 460)
        small := Gui("-Caption +Border +Resize +AlwaysOnTop +E0x40000", "Clase Captura · compacto")
        this.bubble := small
        this.Dark(small)
        this.bubbleTitle := small.AddText("x8 y9 w124 h20 Center +0x100", "CAPTURA")
        this.bubbleTitle.SetFont("s9 bold")
        this.bubbleTitle.OnEvent("Click", (*) => this.Drag(small))
        this.bubbleClock := small.AddText("x8 y32 w124 h20 Center cAEB8CB", "Lista")
        this.bubbleOpen := this.Button(small, "Abrir", "", 8, 58, 124, 32, (*) => this.Plegar())
        this.bubbleStop := this.Button(small, "Detener", "", 8, 96, 124, 32, (*) => this.Detener(), "52222F")
        this.bubbleStop.Visible := false
        this.RegisterWindow(small, "bubble", 120, 100, 140, 100)
        this.Place(g, x, y, this.sizes["main"].w, this.sizes["main"].h)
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
            case "bubble": this.ResizeBubble(width, height)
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
        if !this.windows.Has(hwnd) || (this.windows[hwnd] != "main" && this.windows[hwnd] != "bubble")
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

    ResizeBubble(width, height) {
        this.bubbleTitle.Move(8, 9, width-16, 20)
        this.bubbleClock.Move(8, 32, width-16, 20)
        this.MoveControl(this.bubbleOpen, 8, height-(this.recordButtonsVisible ? 80 : 42), width-16, 32)
        this.MoveControl(this.bubbleStop, 8, height-42, width-16, 32)
    }

    RecordControls(show) {
        this.recordButtonsVisible := show
        this.bubbleStop.Visible := show
        this.bubble.Opt("+MinSize120x" (show ? 138 : 100))
        if show
            this.sizes["bubble"].h := Max(138, this.sizes["bubble"].h)
        if this.folded
            this.bubble.Show(Format("w{} h{} NoActivate", this.sizes["bubble"].w, this.sizes["bubble"].h))
    }

    CaptureSettingsLayout(g) {
        this.settingsLayout := []
        for hwnd, control in g {
            control.GetPos(&x, &y, &w, &h)
            this.settingsLayout.Push({control: control, x: x, y: y, w: w, h: h})
        }
    }

    ResizeSettings(width, height) {
        sx := width/590, sy := height/612
        for item in this.settingsLayout {
            h := Max(item.h, item.h*sy)
            this.MoveControl(item.control, item.x*sx, item.y*sy, item.w*sx, h)
        }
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
        g.GetPos(&actualX, &actualY, &outerW, &outerH)
        WinMove(Max(l,Min(actualX,r-outerW)), Max(t,Min(actualY,b-outerH)), , , "ahk_id " g.Hwnd)
    }

    Drag(g) {
        DllCall("ReleaseCapture")
        SendMessage(0xA1, 2, 0, , "ahk_id " g.Hwnd)
    }

    Button(g, text, icon, x, y, width, height, callback, color := "252930") {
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
        base := this.Color("101114"), fill := this.Color(d.color)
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
        ink := this.Color("E9EBF0")
        pen := DllCall("CreatePen", "int", 0, "int", Max(1, Round(1.6*s)), "uint", ink, "ptr")
        DllCall("SelectObject", "ptr", dc, "ptr", pen)
        DllCall("SelectObject", "ptr", dc, "ptr", DllCall("GetStockObject", "int", 5, "ptr"))
        ix := Round(18*s), iy := Round(h/2), radius := Round(6*s)
        if d.icon = "record" {
            red := DllCall("CreateSolidBrush", "uint", this.Color("FF526D"), "ptr")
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
        A_IconTip := "Clase Captura · lista"
        tray := A_TrayMenu
        tray.Delete()
        tray.Add("Mostrar Clase Captura", (*) => this.ShowMain())
        tray.Add("Traer al centro de la pantalla", (*) => this.ShowMain(true))
        tray.Add("Plegar / expandir", (*) => this.Plegar())
        tray.Add("Grabar / detener", (*) => this.Grabar())
        tray.Add("Ajustes", (*) => this.OpenSettings())
        tray.Add("Ver estado completo", (*) => MsgBox(this.lastMessage, "Estado de Clase Captura", "4096"))
        tray.Add("Salir", (*) => this.Salir())
        tray.Default := "Mostrar Clase Captura"
    }

    ShowMain(center := false) {
        if this.folded
            this.bubble.GetPos(&x, &y)
        else
            this.main.GetPos(&x, &y)
        this.folded := false
        this.bubble.Hide()
        if WinGetMinMax("ahk_id " this.main.Hwnd) != 0
            this.main.Restore()
        if center {
            MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
            scale := A_ScreenDPI/96
            x := l+Max(0,(r-l-this.sizes["main"].w*scale)/2)
            y := t+Max(0,(b-t-this.sizes["main"].h*scale)/2)
        }
        this.Place(this.main, x, y, this.sizes["main"].w, this.sizes["main"].h)
        WinActivate("ahk_id " this.main.Hwnd)
    }

    Plegar() {
        if !DllCall("IsWindowVisible", "ptr", this.main.Hwnd) && !DllCall("IsWindowVisible", "ptr", this.bubble.Hwnd) {
            this.ShowMain(true)
            return
        }
        this.SaveSizes()
        this.folded := !this.folded
        if this.folded {
            this.main.GetPos(&x, &y)
            IniWrite(x, this.config, "ventana", "x"), IniWrite(y, this.config, "ventana", "y")
            this.main.Hide()
            this.Place(this.bubble, x, y, this.sizes["bubble"].w, this.sizes["bubble"].h)
        } else {
            this.bubble.GetPos(&x, &y)
            this.bubble.Hide()
            this.Place(this.main, x, y, this.sizes["main"].w, this.sizes["main"].h)
        }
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
        if this.Busy() || !this.CanLeaveReview()
            return
        if path = "" {
            this.main.Opt("+OwnDialogs")
            path := FileSelect(1, , "Abrir grabación", "Audio y vídeo (*.mp3; *.mp4; *.m4a; *.wav; *.mkv; *.webm; *.flac; *.ogg; *.wma; *.mov)")
        }
        if path = "" || !FileExist(path) || InStr(FileExist(path), "D")
            return
        this.CloseReview()
        this.project := "", this.source := path
        SplitPath(path, &name)
        this.fileLabel.Text := name
        this.Tell("Archivo abierto. Pulsa Transcribir para crear su proyecto.")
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
        this.fileLabel.Text := this.source
        this.Tell("Proyecto abierto. Puedes revisar la transcripción o crear apuntes.")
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
            this.Tell("Ya existe una transcripción. Usa Revisar texto; vuelve a abrir el archivo si quieres otra versión.")
            return
        }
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
        this.bubbleClock.Text := clock
        this.bubbleTitle.Text := this.requestStop && job.action = "capture" ? "GUARDANDO" : status = "recording" ? "GRABANDO" : "EN PROCESO"
        A_IconTip := "Clase Captura · " clock " · " message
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
            this.PaintButton(this.recordButton, "Grabar")
            this.RecordControls(false)
            this.bubbleTitle.Text := "CAPTURA", this.bubbleClock.Text := "Lista"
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
            this.fileLabel.Text := this.source = "" ? "Sin archivo" : this.source
            if status = "done" && job.action = "save" {
                this.dirty := false
                if IsObject(this.review)
                    this.review.Title := "Transcripción · guardada"
            }
            if status = "done" && job.action = "inspect"
                this.OpenSettings()
            if status = "done" && job.action = "transcribe"
                this.Revisar()
            if status = "error"
                TrayTip(message, "Clase Captura · operación fallida", 3)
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
        if IsObject(this.settings) {
            if IsObject(this.job) {
                this.settings.Show()
                return
            }
            this.SaveSizes()
            this.DestroyGui(this.settings)
        }
        g := Gui("+AlwaysOnTop +Resize +Owner" this.main.Hwnd, "Clase Captura · ajustes")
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
        this.regionLabel := g.AddText("x20 y216 w550 h24 c8E96A8", this.cfg["region"] = "" ? "Captura: pantalla completa" : "Región: " this.cfg["region"])
        this.Button(g, "Pantalla completa", "", 20, 246, 180, 30, (*) => this.ClearRegion())
        g.AddText("x225 y252 w40", "FPS")
        fps := g.AddDropDownList("x267 y246 w86 Choose2", ["15", "20", "30"])
        fps.Choose(this.cfg["fps"] = "15" ? 1 : this.cfg["fps"] = "30" ? 3 : 2), this.fields["fps"] := fps
        g.AddText("x370 y252 w105", "Límite (min)")
        this.fields["limit"] := g.AddEdit("x484 y246 w86 Number Background252930", this.cfg["limit"])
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
        language := g.AddDropDownList("x190 y372 w380 Choose1", ["Español", "Detectar automáticamente", "Inglés"])
        language.Choose(Map("es",1,"auto",2,"en",3).Get(this.cfg["language"],1)), this.fields["language"] := language
        g.AddText("x20 y418 w160", "Modelo local de Ollama")
        available := StrSplit(IniRead(this.data "\dispositivos.ini", "ollama", "models", ""), "|")
        ollama := g.AddComboBox("x190 y412 w380", available)
        ollama.Text := this.cfg["ollama"], this.fields["ollama"] := ollama
        g.AddText("x20 y458 w160", "Carpeta de proyectos")
        this.fields["output"] := g.AddEdit("x190 y452 w380 Background252930", this.cfg["output"])
        g.AddText("x20 y498 w550 h42 c8E96A8", "Descargar requiere internet. Transcribir usa sólo modelos descargados. Los apuntes usan Ollama local; escribe su nombre exacto.")
        this.Button(g, "Guardar y detectar fuentes", "", 20, 552, 268, 40, (*) => this.DetectDevices())
        this.Button(g, "Guardar", "", 306, 552, 126, 40, (*) => this.SaveSettings(true), "213B52")
        this.Button(g, "Cerrar", "", 444, 552, 126, 40, (*) => g.Hide())
        g.OnEvent("Close", (*) => g.Hide())
        this.ThemeControls(g)
        this.CaptureSettingsLayout(g)
        this.RegisterWindow(g, "settings", 480, 520, 590, 612)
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
            this.cfg["language"] := ["es","auto","en"][f["language"].Value]
            this.cfg["screen"] := f["screen"].Value, this.cfg["monitor"] := f["monitor"].Value
            this.cfg["model"] := f["model"].Text, this.cfg["fps"] := f["fps"].Text
            this.cfg["ollama"] := Trim(f["ollama"].Text)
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
        outline.BackColor := "FF526D"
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
        g := Gui("+AlwaysOnTop +Resize", "Transcripción · Clase Captura")
        this.review := g
        this.Dark(g)
        this.lv := g.AddListView("x16 y16 w788 h290 -Multi Background1B1E24 cE9EBF0", ["Tiempo", "Texto"])
        for row in this.rows
            this.lv.Add(, this.Time(Floor(Number(row[1]))), row[3])
        this.lv.ModifyCol(1, 100), this.lv.ModifyCol(2, 650)
        this.lv.OnEvent("ItemSelect", (ctrl,row,selected) => this.SelectRow(row,selected))
        this.lv.OnEvent("DoubleClick", (ctrl,row) => this.FocusEditor(row))
        this.editor := g.AddEdit("x16 y320 w788 h110 Multi WantTab Background1B1E24 cE9EBF0")
        this.editor.SetFont("s12", "Consolas")
        this.editor.OnEvent("Change", (*) => this.MarkDirty())
        this.reviewButtons := []
        for i, data in [["Escuchar 15 s",(*) => this.Listen()], ["Guardar edición",(*) => this.SaveReview()],
            ["Crear apuntes",(*) => this.Notes()], ["Ver documento",(*) => this.ViewDocument()], ["Carpeta",(*) => this.OpenFolder()]] {
            this.reviewButtons.Push(this.Button(g, data[1], "", 16+(i-1)*160, 448, 148, 38, data[2]))
        }
        this.reviewHint := g.AddText("x16 y500 w788 h40 c8E96A8", "Selecciona una frase para editarla. Doble clic lleva al editor. Guardar actualiza todos los formatos; los tiempos se conservan.")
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
        listHeight := Max(180,height-260)
        this.lv.Move(16,16,width-32,listHeight)
        this.editor.Move(16,listHeight+30,width-32,100)
        this.lv.ModifyCol(2, Max(180, width-148))
        for i, btn in this.reviewButtons {
            this.MoveControl(btn, 16+(i-1)*((width-32)/5),height-100,(width-48)/5,38)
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
            this.Tell("Guarda la edición antes de crear apuntes.")
            return
        }
        if this.cfg["ollama"] = "" {
            this.OpenSettings()
            this.Tell("Elige un modelo local de Ollama en Ajustes.")
            return
        }
        this.StartJob("notes")
    }

    ViewDocument() {
        path := this.project "\clase.docx"
        if FileExist(path)
            Run('"' path '"')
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
