#Requires AutoHotkey v2.0
#SingleInstance Off
if EnvGet("CI") != "true" || A_Args.Length != 1
    ExitApp(2)
try {
    g := Gui("-Caption +AlwaysOnTop +ToolWindow -DPIScale","Captura · tarjeta de prueba")
    g.BackColor := "163D83"
    g.SetFont("s16 cFFFFFF","Segoe UI")
    g.AddText("x16 y16 w288 h40","PANTALLA DE PRUEBA")
    counter := g.AddText("x16 y76 w288 h70","Momento 0")
    counter.SetFont("s24 bold")
    g.Show("x20 y20 w320 h180")
    DllCall("ShowWindow","ptr",g.Hwnd,"int",5)
    WinActivate("ahk_id " g.Hwnd)
    WinGetPos(&x,&y,&w,&h,"ahk_id " g.Hwnd)
    FileAppend(Format("[ventana]`nx={}`ny={}`nw={}`nh={}`n",x,y,w,h),A_Args[1],"UTF-16")
    started := A_TickCount
    SetTimer(() => counter.Text := "Momento " ((A_TickCount-started)//500),500)
    SetTimer(() => ExitApp(),45000)
} catch as err {
    FileAppend(err.Message,A_Args[1] ".error","UTF-8")
    ExitApp(1)
}
