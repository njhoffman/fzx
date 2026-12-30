# logs colorizer (FZX_LOGS_COLORIZER=(builtin), the default): a log line at a time, flushed after each so a
# followed log shows lines as they come. ccze's job for common logs in one awk pass, a tenth of its time or less;
# a line costs its length (each space-separated piece is scanned on its own).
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
  # the message, a space-separated piece at a time (the scans below are per piece, so a long line costs its
  # length, not its length squared); a quoted string may span pieces
  n = split(line, piece, / /)
  instr = 0
  for (pi = 1; pi <= n; pi++) {
    if (pi > 1 && !instr) out = out " "
    out = out tokens(piece[pi])
  }
  # a string left open at the end of the line
  if (instr) out = out c(str, strbuf)
  print out
  fflush()
}

# tokens(s): one piece of the message, colored. An open quoted string is kept in strbuf (instr set) until a
# later piece closes it, then colored whole
function tokens(s,  o, best, blen, kind, q, p, l, tok, k) {
  o = ""
  if (instr) {
    q = index(s, "\"")
    if (!q) { strbuf = strbuf " " s; return "" }
    o = c(str, strbuf " " substr(s, 1, q)); s = substr(s, q + 1); instr = 0
  }
  while (s != "") {
    best = 0; kind = ""
    if (match(s, /"[^"]*"/)) { best = RSTART; blen = RLENGTH; kind = "str" }
    if (match(s, /"[^"]*$/) && (!best || RSTART < best)) { best = RSTART; blen = RLENGTH; kind = "open" }
    if (match(s, /[a-z]+:\/\/[^ "'<>]+/) && (!best || RSTART < best)) { best = RSTART; blen = RLENGTH; kind = "url" }
    if (match(s, /[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(:[0-9]+)?/) && (!best || RSTART < best)) { best = RSTART; blen = RLENGTH; kind = "ip" }
    if (match(s, /(^|[(=])\/[A-Za-z0-9._@+-][^ ,;:)"']*/)) {
      # the path without the character before it
      p = RSTART; l = RLENGTH
      if (substr(s, p, 1) != "/") { p++; l-- }
      if (!best || p < best) { best = p; blen = l; kind = "path" }
    }
    if (match(s, /[A-Za-z_][A-Za-z0-9_.-]*=/) && (!best || RSTART < best)) { best = RSTART; blen = RLENGTH - 1; kind = "key" }
    if (match(s, /[A-Za-z]+/) && (!best || RSTART < best)) { best = RSTART; blen = RLENGTH; kind = "word" }
    if (!best) return o s
    tok = substr(s, best, blen)
    o = o substr(s, 1, best - 1)
    if (kind == "word") {
      k = tolower(tok)
      o = o ((k in lvl) ? c(col[lvl[k]], tok) : tok)
    } else if (kind == "str") o = o c(str, tok)
    else if (kind == "open") { strbuf = tok; instr = 1 }
    else if (kind == "url") o = o c(url, tok)
    else if (kind == "ip") o = o c(ip, tok)
    else if (kind == "path") o = o c(path, tok)
    else if (kind == "key") o = o c(key, tok)
    s = substr(s, best + blen)
  }
  return o
}
