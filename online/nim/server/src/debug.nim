## Debug Logging Module
## Compile with -d:debug to enable debug output
## In production, compile without -d:debug to disable all debug logs

template debugLog*(msg: string) =
  ## Debug log - only outputs when compiled with -d:debug
  when defined(debug):
    stderr.writeLine(msg)
    stderr.flushFile()

template debugLogf*(msg: string, args: varargs[string, `$`]) =
  ## Debug log with format - only outputs when compiled with -d:debug
  when defined(debug):
    var formatted = msg
    for i, arg in args:
      formatted = formatted.replace("{" & $i & "}", arg)
    stderr.writeLine(formatted)
    stderr.flushFile()

template infoLog*(msg: string) =
  ## Info log - always outputs (for startup messages, etc.)
  echo msg

template warnLog*(msg: string) =
  ## Warning log - always outputs
  stderr.writeLine("⚠️  " & msg)
  stderr.flushFile()

template errorLog*(msg: string) =
  ## Error log - always outputs
  stderr.writeLine("❌ " & msg)
  stderr.flushFile()
