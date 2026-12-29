; Cuánto puede usar Captura de la PC: detecta el equipo, lo explica con íconos y deja elegir.
    InitResources() {
        this.resourcesWindow := 0,this.resourcesNext := 0,this.resourcesSeen := 0,this.powerSets := [],this.tipViews := [],this.tipsKey := ""
        this.cpuTimes := 0,this.cpuBusyNow := 0,this.pc := this.DetectPc()
    }

    PowerNames() {
        return Map("low","Tranquilo","normal","Equilibrado","high","Al máximo")
    }

    ; Se revisa una vez al abrir: núcleos, memoria y si hay una NVIDIA que de verdad se pueda usar.
    DetectPc() {
        pc := {cores:0,ram:0,gpu:false}
        size := 0
        DllCall("GetLogicalProcessorInformationEx","int",0,"ptr",0,"uint*",&size)
        if size {
            info := Buffer(size,0)
            if DllCall("GetLogicalProcessorInformationEx","int",0,"ptr",info,"uint*",&size) {
                position := 0
                while position < size
                    pc.cores += 1,position += NumGet(info,position+4,"uint")
            }
        }
        if !pc.cores
            pc.cores := Max(1,Integer(EnvGet("NUMBER_OF_PROCESSORS") || 2)//2)
        pc.ram := Round(this.Memory().total)
        ; Tener la tarjeta no basta: sin las bibliotecas de CUDA el motor usa el procesador.
        pc.nvidia := FileExist(A_WinDir "\System32\nvcuda.dll") != ""
        pc.gpu := pc.nvidia && DllCall("SearchPathW","ptr",0,"str","cublas64_12.dll","ptr",0,"uint",0,"ptr",0,"ptr",0,"uint") > 0
        pc.weak := !pc.gpu || pc.ram <= 8 || pc.cores <= 4
        return pc
    }

    Memory() {
        status := Buffer(64,0),NumPut("uint",64,status)
        DllCall("GlobalMemoryStatusEx","ptr",status)
        return {total:NumGet(status,8,"uint64")/1073741824,free:NumGet(status,16,"uint64")/1073741824}
    }

    ; Porcentaje del procesador en uso desde la consulta anterior.
    CpuBusy() {
        idle := 0,kernel := 0,user := 0
        DllCall("GetSystemTimes","int64*",&idle,"int64*",&kernel,"int64*",&user)
        previous := this.cpuTimes,this.cpuTimes := [idle,kernel+user]
        if !IsObject(previous) || kernel+user <= previous[2]
            return this.cpuBusyNow
        return this.cpuBusyNow := Round(Max(0,Min(100,100-100*(idle-previous[1])/(kernel+user-previous[2]))))
    }

    OnBattery() {
        status := Buffer(12,0)
        return DllCall("GetSystemPowerStatus","ptr",status) && NumGet(status,0,"uchar") = 0
    }

    ; next: lo que sigue al cerrar (empezar la fila la primera vez).
    ShowResources(next := 0) {
        this.resourcesNext := next
        if this.folded
            this.ShowMain()
        if IsObject(this.resourcesWindow) {
            this.SetButton(this.resourcesOk,next ? "Continuar" : "Listo")
            this.Reveal(this.resourcesWindow),this.RefreshResources()
            return
        }
        pc := this.pc
        g := Gui("+AlwaysOnTop -MaximizeBox +Owner" this.main.Hwnd,"Tu PC · Captura")
        this.resourcesWindow := g,this.Dark(g)
        g.AddText("x20 y18 w440 h30","¿Cuánto puede usar de tu PC?").SetFont("s16 bold")
        this.PcChips(g,20,60,440)
        g.AddText("x20 y126 w440 h38 cAAAAAA",pc.gpu && !pc.weak ? "Tu PC está lista para pasar audio a texto rápido. Elige cuánto quieres que use."
            : !pc.gpu && pc.cores > 4 && pc.ram > 8 ? "Todo el trabajo lo hará el procesador, así que una junta larga puede tardar. Tú decides cuánto usar."
            : "Esta PC puede tardar con juntas largas. Dale más recursos y cierra lo que no uses: terminará antes.")
        this.PowerCards(g,20,172,440,100),this.PowerTips(g,20,284,440,96)
        this.memoryMeter := this.Button(g,"Memoria libre","memory",20,392,215,44,0,"0F0F0F","meter")
        this.cpuMeter := this.Button(g,"Procesador libre","cpu",245,392,215,44,0,"0F0F0F","meter")
        this.resourcesOk := this.Button(g,next ? "Continuar" : "Listo","check",20,450,440,42,(*) => this.CloseResources(),"FF0033")
        g.OnEvent("Close",(*) => this.CloseResources()),g.OnEvent("Escape",(*) => this.CloseResources())
        this.Reveal(g,"w480 h512")
        this.RefreshResources(true)
    }

    PcChips(g,x,y,width) {
        pc := this.pc,third := (width-20)/3
        for i,item in [["cpu",pc.cores (pc.cores = 1 ? " núcleo" : " núcleos"),"Procesador",pc.cores > 4],
            ["memory",pc.ram " GB","Memoria",pc.ram > 8],["screen",pc.gpu ? "NVIDIA lista" : "No se usa","Tarjeta gráfica",pc.gpu]] {
            chip := this.Button(g,item[2],item[1],x+(i-1)*(third+10),y,third,54,0,"181818","chip",item[3])
            this.buttons[chip.Hwnd].on := item[4],this.PaintButton(chip,item[2])
        }
    }

    PowerCards(g,x,y,width,height) {
        cards := Map(),third := (width-20)/3
        for i,item in [["low","leaf","Casi no se nota"],["normal","gauge","Puedes trabajar"],["high","bolt","Termina antes"]]
            cards[item[1]] := this.Button(g,this.PowerNames()[item[1]],item[2],x+(i-1)*(third+10),y,third,height,ObjBindMethod(this,"ChoosePower",item[1]),"212121","choice",item[3])
        this.powerSets.Push(cards),this.RefreshPower()
    }

    PowerTips(g,x,y,width,height) {
        this.tipViews.Push(this.Button(g,"","",x,y,width,height,0,"181818","tips"))
    }

    RefreshPower() {
        for cards in this.powerSets
            for level,card in cards {
                data := this.buttons[card.Hwnd],on := level = this.cfg["power"]
                if data.on != on
                    data.on := on,this.PaintButton(card,data.text)
            }
        key := this.cfg["power"] "|" this.OnBattery()
        if key != this.tipsKey {
            this.tipsKey := key
            for view in this.tipViews
                this.PaintButton(view,"")
        }
    }

    CloseResources() {
        this.resourcesWindow.Hide()
        IniWrite("1",this.config,"interfaz","recursos_v1")
        next := this.resourcesNext,this.resourcesNext := 0
        if next
            next()
    }

    ChoosePower(level,*) {
        this.cfg["power"] := level,this.Persist()
        ; La transcripción en curso también lo toma, sin empezar de nuevo.
        if IsObject(this.task)
            try {
                file := FileOpen(this.task.dir "\potencia","w","UTF-8-RAW")
                file.Write(level),file.Close()
            }
        this.RefreshPower(),this.RefreshResources(true),this.UpdateQueueWindow()
        if IsObject(this.task)
            this.Flash("El cambio se notará en unos minutos, sin perder lo avanzado.")
    }

    RefreshResources(force := false) {
        if !IsObject(this.resourcesWindow) || !DllCall("IsWindowVisible","ptr",this.resourcesWindow.Hwnd)
            return
        if !force && A_TickCount-this.resourcesSeen < 1000
            return
        this.resourcesSeen := A_TickCount
        ; Se ve subir al cerrar programas: así se entiende por qué conviene.
        memory := this.Memory(),busy := this.CpuBusy()
        this.Meter(this.memoryMeter,100*memory.free/memory.total,Format("{:.1f} GB",memory.free),memory.free >= 2.5)
        this.Meter(this.cpuMeter,100-busy,(100-busy) " %",busy <= 60)
        this.RefreshPower()
    }

    Meter(control,percent,text,good) {
        data := this.buttons[control.Hwnd],key := Round(percent) "|" text "|" good
        if data.key != key
            data.key := key,data.percent := percent,data.value := text,data.on := good,this.PaintButton(control,data.text)
    }

    PaintTips(c) {
        this.Box(c,0,0,c.w,c.h,12,"181818")
        if this.cfg["power"] = "high" {
            this.Write(c,"Para que rinda, deja abierto sólo lo necesario:",16,8,c.w-32,20,12.5,"F1F1F1",0,"Segoe UI Semibold")
            battery := this.OnBattery(),col := c.w/3
            for i,tip in [["globe","Cierra pestañas`ndel navegador",false],["game","Cierra juegos`ny editores",false],["plug",battery ? "Conecta`nel cargador" : "Cargador`nconectado",battery]] {
                x := col*(i-1)
                this.Glyph(c,tip[1],x+30,60,20,tip[3] ? "FFB74D" : "3EA6FF")
                this.Write(c,tip[2],x+50,38,col-52,44,11.5,tip[3] ? "FFB74D" : "AAAAAA",0,,true)
            }
        } else {
            low := this.cfg["power"] = "low"
            this.Glyph(c,low ? "leaf" : "gauge",38,c.h/2,28,"3EA6FF")
            this.Write(c,low ? "Tarda más, pero tu PC queda libre para llamadas, juegos o programas pesados."
                : "Buen punto medio: avanza a buen ritmo mientras navegas o trabajas.",74,0,c.w-90,c.h,13,"AAAAAA",0,,true)
        }
    }
