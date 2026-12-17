!macro NSIS_HOOK_POSTUNINSTALL
  ${If} $DeleteAppDataCheckboxState = 1
  ${AndIf} $UpdateMode <> 1
    RMDir /r "$LOCALAPPDATA\DigUpSwiftNPU\index"
    RMDir /r "$LOCALAPPDATA\DigUpSwiftNPU\cache"
  ${EndIf}
!macroend
