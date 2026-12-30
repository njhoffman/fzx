# logs colorizer (FZX_LOGS_COLORIZER=(builtin), the default): a log line at a time, flushed after each so a
# followed log shows lines as they come. ccze's job for common logs in one awk pass, a tenth of its time or less.
#   the head: a timestamp (ISO 8601, syslog's "Mon DD HH:MM:SS", or a bare time), then on syslog lines the
#   host and program[pid]:
#   the message: level words (error, warning, info, debug and their kin), "quoted" text, the key of
#   key=value, IP addresses, URLs and paths
# Lines that already carry colors pass through as they are. Colors come in as -v name=SGR (logs::colorizer).
# POSIX awk (mawk too): no \b, no interval expressions, no IGNORECASE.

function c(code, s) { return code == "" ? s : "\033[" code "m" s "\033[0m" }

BEGIN {
  split("error err errors fail failed failure fatal crit critical panic emerg emergency alert denied refused " \
    "segfault oops exception traceback invalid unable cannot", w, " ")
  for (i in w) lvl[w[i]] = "err"
  split("warn warning warnings deprecated timeout retry retrying", w, " ")
  for (i in w) lvl[w[i]] = "warn"
  split("info notice ok success successful succeeded started starting done ready connected accepted", w, " ")
  for (i in w) lvl[w[i]] = "ok"
  split("debug trace verbose", w, " ")
  for (i in w) lvl[w[i]] = "dbg"
  col["err"] = err; col["warn"] = warn; col["ok"] = ok; col["dbg"] = dim
}

# colored already (a program's own output): as it is
index($0, "\033[") { print; fflush(); next }

{
  line = $0
  out = ""
  # the timestamp
  if (match(line, /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][T ][0-9][0-9]:[0-9][0-9]:[0-9][0-9][0-9.,]*(Z|[+-][0-9][0-9]:?[0-9][0-9])?/) ||
    match(line, /^[A-Z][a-z][a-z] +[0-9]+ [0-9][0-9]:[0-9][0-9]:[0-9][0-9]/) ||
    match(line, /^\[?[0-9][0-9]:[0-9][0-9]:[0-9][0-9][0-9.,]*\]?/)) {
    out = c(time, substr(line, 1, RLENGTH))
    line = substr(line, RLENGTH + 1)
    # syslog: " host program[pid]: "
    if (match(line, /^ [A-Za-z0-9._-]+ [^ :[]+(\[[0-9]+\])?: /)) {
      hlen = RLENGTH
      head = substr(line, 2, hlen - 3)
      sp = index(head, " ")
      out = out " " c(host, substr(head, 1, sp - 1)) " "
      prog = substr(head, sp + 1)
      if (match(prog, /\[[0-9]+\]$/))
        out = out c(program, substr(prog, 1, RSTART - 1)) c(dim, "[") c(pid, substr(prog, RSTART + 1, RLENGTH - 2)) c(dim, "]")
      else
        out = out c(program, prog)
      out = out ": "
      line = substr(line, hlen + 1)
    }
  }
  # the message, token by token: the earliest match of any kind wins
  while (line != "") {
    best = 0; kind = ""
    if (match(line, /"[^"]*"/)) { best = RSTART; blen = RLENGTH; kind = "str" }
    if (match(line, /[a-z]+:\/\/[^ "'<>]+/) && (!best || RSTART < best)) { best = RSTART; blen = RLENGTH; kind = "url" }
    if (match(line, /[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(:[0-9]+)?/) && (!best || RSTART < best)) { best = RSTART; blen = RLENGTH; kind = "ip" }
    if (match(line, /(^|[ (=])\/[A-Za-z0-9._@+-][^ ,;:)"']*/) && (!best || RSTART < best)) {
      # the path without the character before it
      s = RSTART; l = RLENGTH
      if (substr(line, s, 1) != "/") { s++; l-- }
      if (!best || s < best) { best = s; blen = l; kind = "path" }
    }
    if (match(line, /[A-Za-z_][A-Za-z0-9_.-]*=/) && (!best || RSTART < best)) { best = RSTART; blen = RLENGTH - 1; kind = "key" }
    if (match(line, /[A-Za-z]+/) && (!best || RSTART < best)) { best = RSTART; blen = RLENGTH; kind = "word" }
    if (!best) { out = out line; break }
    tok = substr(line, best, blen)
    out = out substr(line, 1, best - 1)
    if (kind == "word") {
      k = tolower(tok)
      out = out ((k in lvl) ? c(col[lvl[k]], tok) : tok)
    } else if (kind == "str") out = out c(str, tok)
    else if (kind == "url") out = out c(url, tok)
    else if (kind == "ip") out = out c(ip, tok)
    else if (kind == "path") out = out c(path, tok)
    else if (kind == "key") out = out c(key, tok)
    line = substr(line, best + blen)
  }
  print out
  fflush()
}
