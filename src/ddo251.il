; DDO251 0.33 - Resizable larger forms; Traditional Chinese UI; manual-edit handoff retained.
; 2026-12-03 patch: accept X25.1 report Net marker " (R)" (e.g. "GND (R)") in Via matching.
; Compatibility with 17.4 / X24 / X25 requires runtime validation.
; Original implementation. Candidate review, not a connectivity sign-off tool.
; ASCII source. No auto-save, no settings-file changes, no network access.
; Installation: skill load("C:/skill/ddo251.il")
; Command: ddo251
; Stable public command: keep ddo251 across future releases.
; All hd2533* session variables below are dynamically scoped by hd2533Run.

; Non-modal feedback. Full detail stays in Command; the first line is visible
; in Result; the same form remains alive throughout target picking.
procedure(hd2533Notice(message)
  hd2533LastMessage = message
  axlMsgPut(message)
  when(hd2533Form
    errset(axlFormSetField(hd2533Form "result"
      if(strlen(car(parseString(message "\n"))) <= 72 then
        car(parseString(message "\n")) else hd2533Text(61))) nil)
  )
  t
)

; Each page's Delete operates on that page's list, never another tab's source.
procedure(hd2533DeleteFrom(field)
  let((following seen source)
    hd2533DeleteSucceeded = nil
    hd2533Pick(field nil)
    when(hd2533Selected && field == "lines" && hd2533AutoNext
      source = cadr(hd2533Selected)
      ; Rows are stored in reverse display order. Capture identities, not indices.
      foreach(row reverse(hd2533Rows)
        when(caddr(row) == "clines"
          if(seen then following = cons(cadr(row) following)
            else when(cadr(row) == source seen = t))
        )
      )
      following = reverse(following)
    )
    if(hd2533Selected then
      hd2533Delete()
      when(hd2533DeleteSucceeded && field == "lines" && hd2533AutoNext
        hd2533AdvanceLine(following))
    else unless(hd2533UnresolvedSelected
      hd2533Notice(hd2533Text(0))))
  )
)

procedure(hd2533AdvanceLine(following)
  let((next selected)
    foreach(obj following
      unless(next
        foreach(row hd2533Rows
          when(caddr(row) == "clines" && cadr(row) == obj && hd2533Live(obj)
            next = row))
      )
    )
    if(next then
      ; Suppress navigation callbacks while selecting the next visible list row.
      unwindProtect(
        progn(
          hd2533Refreshing = t
          axlFormListSelect(hd2533Form "lines" car(next))
        )
        hd2533Refreshing = nil
      )
      selected = hd2533SelectedItems("lines")
      if(length(selected) == 1 && car(selected) == car(next) then
        hd2533Pick("lines" t)
        when(hd2533Selected
          hd2533Notice(strcat(hd2533Text(1) car(next))))
      else
        hd2533Selected = nil
        hd2533Notice(hd2533Text(2))
      )
    else
      hd2533Selected = nil
      hd2533Notice(hd2533Text(3))
    )
  )
)

; Stable labels within this session, including after Undo and refresh.
procedure(hd2533LineNumber(obj)
  let((entry)
    entry = assoc(obj hd2533LineIds)
    unless(entry
      hd2533NextLineId = hd2533NextLineId + 1
      entry = list(obj hd2533NextLineId)
      hd2533LineIds = cons(entry hd2533LineIds))
    cadr(entry)
  )
)

procedure(hd2533Collect(kind)
  let((items)
    axlClearSelSet()
    axlSetFindFilter(?enabled list("noall" "invisible" kind)
                    ?onButtons list(kind))
    axlAddSelectAll()
    items = axlGetSelSet()
    axlClearSelSet()
    items
  )
)

procedure(hd2533Net(obj)
  if(obj->net then obj->net->name else "<no net>")
)

; Named nets require exact names, including a real net named "Dummy Net".
; A native "Dummy Net" report marker may represent an absent net or an
; existing net reference with an empty/nil name. No wildcard net matching.
; Geometry, span, padstack and uniqueness are still checked by the caller.
; Allegro X25.1 reports may append " (R)" to the Net column (e.g. "GND (R)").
; Only that exact trailing marker is removed; the rest must still match exactly.
procedure(hd2533ReportNetBase(reportName)
  let((n)
    n = strlen(reportName)
    if(n > 4 && substring(reportName n - 3 4) == " (R)" then
      hd2533Trim(substring(reportName 1 n - 4))
    else reportName)
  )
)
procedure(hd2533ReportNetMatches(obj reportName)
  let((netRef netName baseName)
    netRef = obj->net
    baseName = hd2533ReportNetBase(reportName)
    if(netRef then
      netName = netRef->name
      if(netName == nil || netName == "" then
        reportName == "Dummy Net" || baseName == "Dummy Net"
      else
        netName == reportName || netName == baseName
      )
    else
      member(baseName '("Not on a Net" "<no net>" "Dummy Net"))
    )
  )
)

procedure(hd2533Reason(obj kind)
  if(kind == "vias" then hd2533ReportCandidate(obj) else
  let((links count)
    links = axlDBGetConnect(obj t)
    count = length(links)
    cond(
      (count < 2 sprintf(nil "REVIEW: API connections=%d" count))
      (t nil)
    )
  )
  )
)

; Symbol-etch Vias are allowed only through the unique native-report mapping.
; Symbol Lines/Shapes retain their original protection.
; Any error in this check is treated as a refusal by the caller.
procedure(hd2533Block(obj kind)
  cond(
    (obj->symbolEtch &&
      !(kind == "vias" && obj->objType == "via" && hd2533ReportCandidate(obj))
      hd2533Text(4))
    (obj->prop->FIXED hd2533Text(5))
    (obj->prop->OK_DANGLE hd2533Text(6))
    (obj->prop->FILLET hd2533Text(7))
    (kind == "vias" && obj->testPoint hd2533Text(8))
    (kind == "vias" && rexMatchp("_VOID$" obj->name)
      hd2533Text(9))
    (t nil)
  )
)

; One display layer per candidate. Vias span layers: use their start layer.
; This is a viewing choice, not a claim about the via's electrical connection.
procedure(hd2533ViewLayer(obj kind)
  let((full parts)
    full = if(kind == "vias" then car(obj->startEnd) else obj->layer)
    when(stringp(full) && full != ""
      parts = parseString(full "/")
      car(last(parts))
    )
  )
)

procedure(hd2533ShowLayer(obj kind)
  let((layer previous result)
    result = errset(hd2533ViewLayer(obj kind) t)
    layer = if(result then car(result) else nil)
    if(layer then
      previous = axlVisibleGet()
      result = errset(
        progn(
          axlVisibleDesign(nil)
          axlVisibleLayer(strcat("ETCH/" layer) t)
          axlVisibleLayer(strcat("PIN/" layer) t)
          axlVisibleLayer(strcat("VIA CLASS/" layer) t)
          axlFlushDisplay()
          t
        ) t)
      unless(result && car(result)
        axlVisibleSet(previous)
        axlMsgPut("DDO251 v0.33: layer display failed; previous visibility restored.")
      )
    else
      axlMsgPut("DDO251 v0.33: unable to determine display layer; visibility unchanged.")
    )
    layer
  )
)

procedure(hd2533Label(obj kind number reason)
  let((where layer padstack span)
    if(kind == "vias" then
      where = sprintf(nil "%L" obj->xy)
      padstack = obj->name
      span = obj->startEnd
      layer = strcat(car(last(parseString(car(span) "/"))) "/"
                     car(last(parseString(cadr(span) "/"))))
    else
      layer = car(last(parseString(obj->layer "/")))
      where = sprintf(nil "%L" obj->bBox)
      padstack = "-"
    )
    sprintf(nil "%s | %s | %s | %s | #%d"
      hd2533Net(obj) padstack where layer number)
  )
)

procedure(hd2533Live(obj)
  let((probe)
    probe = errset(obj->objType nil)
    probe && stringp(car(probe)) && car(probe) != "removed"
  )
)

procedure(hd2533Unhighlight()
  let((live)
    foreach(obj hd2533Lit
      when(hd2533Live(obj) live = cons(obj live))
    )
    when(live errset(axlDehighlightObject(live) nil))
    hd2533Lit = nil
  )
)

; Wake only this tool's event wait, not a nested target-point selection.
procedure(hd2533CloseForm(form)
  errset(axlFormClose(form) t)
  hd2533Form = nil
  when(hd2533Waiting axlFinishEnterFun())
)

; Explicitly keep the registered interactive command on the stack.
; Canvas picks outside Pick Target Net do not modify the selected source.
procedure(hd2533UseFormNotice()
  hd2533Notice(hd2533Text(62))
)

; Popup changes live only inside the cleanup wait. Target selection and
; native manual editing run after the unwind restores the standard popup.
procedure(hd2533WaitForForm()
  let((event popup)
    popup = axlUIPopupDefine(nil
      list(list(hd2533Text(63) 'hd2533UseFormNotice)))
    unless(popup error("Could not create cleanup-only popup.\n"))
    unwindProtect(
      progn(
        axlUICmdPopupSet(popup)
        axlUIPopupSet(popup)
        while(hd2533Form && !hd2533PickRequested
          hd2533Waiting = t
          event = axlEnterEvent('(PICK) hd2533Text(62) nil)
          hd2533Waiting = nil
          when(hd2533Form && !hd2533PickRequested
            if(event then
              caseq(event->type
                (DONE hd2533UseFormNotice())
                (CANCEL hd2533UseFormNotice())
              )
            else
              ; An unclassified API failure is not a user Done/Cancel.
              ; Unwind the transaction safely rather than busy-loop on nil.
              error("Cleanup event wait returned nil unexpectedly.\n")
            )
          )
        )
      )
      progn(
        hd2533Waiting = nil
        axlUIPopupSet(nil)
        axlUICmdPopupSet(nil)
      )
    )
  )
)

; Rebuilding list widgets must not trigger navigation through list callbacks.
procedure(hd2533Scan()
  unwindProtect(
    progn(hd2533Refreshing = t hd2533ScanBody())
    hd2533Refreshing = nil
  )
)
procedure(hd2533ScanBody()
  let((objects result reason label labels field kind total)
    hd2533Unhighlight()
    hd2533Rows = nil
    hd2533UnresolvedSelected = nil
    hd2533Skipped = 0
    hd2533Selected = nil
    total = 0
    foreach(pair '(("lines" "clines"))
      field = car(pair)
      kind = cadr(pair)
      axlMsgPut(sprintf(nil "Cleanup scan: scanning %s..." field))
      labels = nil
      axlFormListDeleteAll(hd2533Form field)
      ; Enumeration failures abort the scan, rather than show a clean result.
      objects = hd2533Collect(kind)
      foreach(obj objects
        result = errset(
          if(obj->symbolEtch then nil else hd2533Reason(obj kind)) t)
        if(result then
          reason = car(result)
          when(reason
            total = total + 1
            result = errset(hd2533Label(obj kind
              if(kind == "clines" then hd2533LineNumber(obj) else total) reason) t)
            if(result then
              label = car(result)
              labels = cons(label labels)
              ; Store direct DBID; never parse coordinates to recover an object.
              hd2533Rows = cons(list(label obj kind reason) hd2533Rows)
            else
              hd2533Skipped = hd2533Skipped + 1
            )
          )
        else
          hd2533Skipped = hd2533Skipped + 1
        )
      )
      when(labels axlFormSetField(hd2533Form field reverse(labels)))
    )
    axlMsgPut("Cleanup scan: indexing and matching Vias...")
    hd2533ScanReportVias()
    axlMsgPut(sprintf(nil "DDO251 v0.33: %d candidates, %d query errors, %d pending edits. Review required."
      length(hd2533Rows) hd2533Skipped hd2533Changes))
    t
  )
)

 ; These controls are single-select. Multi-select getter is a compatibility fallback.
procedure(hd2533SelectedItems(field)
  let((value)
    value = axlFormGetField(hd2533Form field)
    if(stringp(value) && value != "" then list(value)
      else axlFormListGetSelItems(hd2533Form field))
  )
)

procedure(hd2533Pick(field navigate)
  let((selected row)
    hd2533Unhighlight()
    hd2533Selected = nil
    hd2533UnresolvedSelected = nil
    selected = hd2533SelectedItems(field)
    when(selected
      row = assoc(car(selected) hd2533Rows)
      when(row
        cond(
          (!cadr(row)
            hd2533UnresolvedSelected = t
            axlMsgPut(nth(3 row))
            hd2533Notice(hd2533Text(10)))
          (hd2533Live(cadr(row))
            hd2533Selected = row
            when(navigate
              hd2533Lit = list(cadr(row))
              hd2533ShowLayer(cadr(row) caddr(row))
              axlHighlightObject(hd2533Lit)
              axlZoomToDbid(hd2533Lit t)
            ))
          (t
            hd2533Scan()
            hd2533Notice(hd2533Text(11)))
        )
      )
    )
  )
)

procedure(hd2533Delete()
  let((obj kind checked reason blocked result reportRecord)
    if(hd2533Selected then
      obj = cadr(hd2533Selected)
      kind = caddr(hd2533Selected)
      checked = errset(list(hd2533Reason(obj kind) hd2533Block(obj kind)) t)
      if(checked then
        reason = car(car(checked))
        blocked = cadr(car(checked))
        cond(
          (blocked hd2533Notice(blocked))
          (!reason hd2533Notice(hd2533Text(12)))
          (t
            ; The user authorizes deletion of ONE highlighted object.
            progn(hd2533Notice(strcat(
              hd2533Text(13)
              hd2533Text(14)
              car(hd2533Selected)))
              hd2533Unhighlight()
              axlClearSelSet()
              reportRecord = hd2533SourceRecord(obj)
              hd2533MarkEdit(list(obj))
              result = errset(axlDeleteObject(obj) t)
              if(result && car(result) then
                hd2533RecordEdit()
                hd2533DeleteSucceeded = t
                when(kind == "vias" hd2533RemoveProcessedVia(reportRecord))
                hd2533Notice(hd2533Text(15))
              else
                hd2533RollbackEdit()
                hd2533Notice(hd2533Text(16))
              )
              hd2533Scan()
            )
          )
        )
      else
        hd2533Notice(hd2533Text(17))
      )
    else
      hd2533Notice(hd2533Text(18))
    )
  )
)


 ; One batch = one undo mark. Only the current Lines snapshot is eligible.
; Validate each still-live object again; never iterate newly exposed candidates.
procedure(hd2533DeleteAllLines()
  let((snapshot checked result obj done skipped failed marked)
    done = 0
    skipped = 0
    foreach(row reverse(hd2533Rows)
      when(caddr(row) == "clines" snapshot = cons(cadr(row) snapshot)))
    snapshot = reverse(snapshot)
    if(snapshot then
      hd2533Unhighlight()
      axlClearSelSet()
      hd2533MarkEdit(snapshot)
      marked = t
      unwindProtect(
        progn(
          foreach(item snapshot
            unless(failed
              obj = item
              checked = if(hd2533Live(obj) then
                errset(list(hd2533Reason(obj "clines") hd2533Block(obj "clines")) t)
                else nil)
              if(checked && car(car(checked)) && !cadr(car(checked)) then
                result = errset(axlDeleteObject(obj) t)
                if(result && car(result) then done = done + 1
                  else failed = t)
              else skipped = skipped + 1)
            )
          )
          if(failed || done == 0 then
            hd2533RollbackEdit()
          else
            hd2533RecordEdit())
          marked = nil
        )
        when(marked hd2533RollbackEdit())
      )
      hd2533Scan()
      if(failed then
        hd2533Notice(hd2533Text(19))
      else
        hd2533Notice(sprintf(nil
          hd2533Text(20)
          done skipped)))
    else
      hd2533Notice(hd2533Text(21)))
  )
)

; Existing net names only: input is data, never evaluated as SKILL code.
procedure(hd2533FindNet(name)
  let((found)
    foreach(net axlDBGetDesign()->nets
      when(net->name == name found = net)
    )
    found
  )
)

; Connections are evidence for review, not an unconditional rejection.
; This query must succeed before the confirmation or any database mutation.
procedure(hd2533ConnectionReview(obj target)
  let((message count netName detail)
    message = ""
    count = 0
    foreach(link axlDBGetConnect(obj t)
      unless(link == obj
        netName = hd2533Net(link)
        unless(netName == target
          count = count + 1
          detail = sprintf(nil "%s | Net %s" link->objType netName)
          axlMsgPut(strcat("DDO251 connection review: " detail))
          when(count <= 8
            message = strcat(message detail "\n")
          )
        )
      )
    )
    if(count > 0 then
      strcat(sprintf(nil
        hd2533Text(22) count)
        message
        if(count > 8 then "Additional entries are in Command output.\n" else "")
        "Changing this via may introduce a short or disconnection.\n"
        "Connection details logged; running the requested assignment.\n\n")
    else
      ""
    )
  )
)

; Snapshot uses copied values, not a reference to the original property's DBID.
; The printed user-property representation also checks preservation of those
; properties. Internal/system properties and backdrill require runtime QA.
procedure(hd2533ViaSnapshot(obj)
  sprintf(nil "%L" list(obj->xy obj->name obj->startEnd
    obj->rotation obj->isMirrored axlDBGetProperties(obj)))
)

procedure(hd2533ChangeNet()
  let((obj target oldNet blocked snapshot result verified review failure reportRecord)
    cond(
      (!hd2533Selected hd2533Notice(hd2533Text(23)))
      (caddr(hd2533Selected) != "vias"
        hd2533Notice(hd2533Text(24)))
      (t
        obj = cadr(hd2533Selected)
        target = axlFormGetField(hd2533Form "targetNet")
        oldNet = hd2533Net(obj)
        blocked = hd2533Block(obj "vias")
        cond(
          (blocked hd2533Notice(blocked))
          (!target || target == ""
            hd2533Notice(hd2533Text(25)))
          (!hd2533FindNet(target)
            hd2533Notice(hd2533Text(26)))
          (oldNet == target hd2533Notice(hd2533Text(27)))
          (!hd2533Reason(obj "vias")
            hd2533Notice(hd2533Text(28)))
          (t
            snapshot = hd2533ViaSnapshot(obj)
            review = hd2533ConnectionReview(obj target)
            progn(hd2533Notice(strcat(review sprintf(nil
              hd2533Text(29)
              oldNet target obj->name obj->xy)))
              hd2533Unhighlight()
              axlClearSelSet()
              reportRecord = hd2533SourceRecord(obj)
              hd2533MarkEdit(list(obj))
              ; No delete/recreate fallback, no attached cline net changes.
              result = errset(axlChangeNet(obj target) t)
              verified = nil
              failure = nil
              cond(
                (!result failure = hd2533Text(30))
                (!car(result) failure = hd2533Text(31))
                (t
                  verified = errset(list(hd2533Net(obj) hd2533ViaSnapshot(obj)) t)
                  cond(
                    (!verified failure = hd2533Text(32))
                    (car(car(verified)) != target
                      failure = sprintf(nil hd2533Text(33)
                        target car(car(verified))))
                    (cadr(car(verified)) != snapshot
                      failure = hd2533Text(34))
                  )
                )
              )
              if(!failure then
                hd2533RecordEdit()
                hd2533RemoveProcessedVia(reportRecord)
                hd2533Notice(sprintf(nil hd2533Text(35)
                  oldNet target))
              else
                axlMsgPut(strcat("DDO251 Change Net: " failure))
                hd2533RollbackEdit()
                hd2533Notice(strcat(failure
                  hd2533Text(36)))
              )
              hd2533Scan()
            )
          )
        )
      )
    )
  )
)


; Keep the non-blocking form alive, preserving its tab and list selection.
; Wake the event wait; perform the target pick outside the form callback.
procedure(hd2533RequestPick(form)
  if(hd2533Selected && caddr(hd2533Selected) == "vias" then
    hd2533ResumeSource = cadr(hd2533Selected)
    hd2533Target = ""
    hd2533PickRequested = t
    hd2533Unhighlight()
    hd2533PickBusy = t
    when(hd2533Waiting axlFinishEnterFun())
  else
    hd2533Notice(hd2533Text(37))
  )
)

procedure(hd2533ReadPickedNet(obj)
  let((net parent probe)
    ; A segment may expose its net through its owning cline/path.
    probe = errset(obj->net nil)
    net = if(probe then car(probe) else nil)
    when(!net && member(obj->objType '("line" "arc"))
      parent = obj->parent
      when(parent && parent->objType == "path" net = parent->net)
    )
    if(net then net->name else nil)
  )
)

procedure(hd2533PickTarget()
  let((savedEnabled savedButtons items picked result name)
    savedEnabled = axlGetFindFilter(nil)
    savedButtons = axlGetFindFilter(t)
    hd2533Target = ""
    unwindProtect(
      progn(
        axlClearSelSet()
        ; "pins" includes component pads. "clines" selects electrical routing;
        ; non-electrical silkscreen/board-outline lines are not net sources.
        axlSetFindFilter(
          ?enabled '("noall" "vias" "shapes" "pins" "clines" "clinesegs")
          ?onButtons '("vias" "shapes" "pins" "clines" "clinesegs"))
        axlMsgPut("DDO251 v0.33: pick a target Via, Shape, Pad/Pin or electrical Cline. Cancel to return.")
        if(axlSingleSelectPoint() then
          items = axlGetSelSet()
          if(length(items) == 1 then
            picked = car(items)
            result = errset(hd2533ReadPickedNet(picked) t)
            name = if(result then car(result) else nil)
            if(name && name != "" && hd2533FindNet(name) then
              axlHighlightObject(picked)
              progn(hd2533Notice(sprintf(nil
                hd2533Text(38)
                name picked->objType))
                hd2533Target = name
              )
            else
              hd2533Notice(hd2533Text(39))
            )
          else
            hd2533Notice(hd2533Text(40))
          )
        else
          hd2533Notice(hd2533Text(41))
        )
      )
      progn(
        when(picked && hd2533Live(picked) errset(axlDehighlightObject(picked) nil))
        axlClearSelSet()
        axlSetFindFilter(?enabled savedEnabled ?onButtons savedButtons)
      )
    )
  )
)

procedure(hd2533RestoreSource()
  when(hd2533ResumeSource
    when(hd2533Live(hd2533ResumeSource)
      foreach(row hd2533Rows
        when(hd2533Live(cadr(row)) && cadr(row) == hd2533ResumeSource && caddr(row) == "vias"
          hd2533Selected = row
        )
      )
    )
    if(hd2533Selected then
      hd2533Lit = list(cadr(hd2533Selected))
      hd2533ShowLayer(cadr(hd2533Selected) "vias")
      axlHighlightObject(hd2533Lit)
    else
      axlMsgPut("DDO251 v0.33: source Via could not be restored. Select it again from Dangling Vias.")
    )
    hd2533ResumeSource = nil
  )
)


; List state is immutable: ReadReport and removal build new lists, never rplaca.
; Update does not add a mark or discard this history.

; Use actual net presence/name, not display aliases, when verifying rollback.
procedure(hd2533ObjectSignature(obj)
  if(obj->objType == "via" then
    sprintf(nil "%L" list("via" if(obj->net then list(t obj->net->name) else nil)
      hd2533ViaSnapshot(obj)))
  else
    sprintf(nil "%L" list(obj->objType hd2533Net(obj) obj->layer obj->bBox
      axlDBGetProperties(obj)))
  )
)
; Expected = (kind signature pre-edit multiplicity), no persistent DBID needed.
procedure(hd2533Locator(obj)
  if(obj->objType == "via" then
    sprintf(nil "%L" list("via" obj->name obj->xy obj->startEnd))
  else sprintf(nil "%L" list(obj->objType obj->layer obj->bBox)))
)
procedure(hd2533CaptureExpected(objects)
  let((wanted targets counts expected kind signature locator key kinds)
    wanted = makeTable('ddoWanted nil)
    counts = makeTable('ddoCounts 0)
    foreach(obj objects
      kind = if(obj->objType == "via" then "vias" else "clines")
      signature = hd2533ObjectSignature(obj)
      locator = hd2533Locator(obj)
      wanted[locator] = t
      unless(member(kind kinds) kinds = cons(kind kinds))
      key = list(kind signature locator)
      unless(member(key targets) targets = cons(key targets)))
    foreach(kind kinds
      foreach(obj hd2533Collect(kind)
        when(wanted[hd2533Locator(obj)]
          signature = hd2533ObjectSignature(obj)
          counts[signature] = counts[signature] + 1)))
    foreach(key targets
      unless(counts[cadr(key)] > 0 error("Cannot capture source object for Undo verification.\\n"))
      expected = cons(list(car(key) cadr(key) counts[cadr(key)] nth(2 key)) expected))
    expected
  )
)
procedure(hd2533VerifyExpected(expected)
  let((counts wanted good signature kinds)
    good = t
    counts = makeTable('ddoVerifyCounts 0)
    wanted = makeTable('ddoVerifyWanted nil)
    foreach(entry expected
      wanted[nth(3 entry)] = t
      unless(member(car(entry) kinds) kinds = cons(car(entry) kinds)))
    foreach(kind kinds
      foreach(obj hd2533Collect(kind)
        when(wanted[hd2533Locator(obj)]
          signature = hd2533ObjectSignature(obj)
          counts[signature] = counts[signature] + 1)))
    foreach(entry expected
      when(counts[cadr(entry)] != nth(2 entry)
        good = nil
        axlMsgPut(sprintf(nil "UNDO MISMATCH: %s expected count %d, got %d; signature %s"
          car(entry) nth(2 entry) counts[cadr(entry)] cadr(entry)))))
    good
  )
)
procedure(hd2533RollbackEdit()
  unless(hd2533EditTransactions error("No edit transaction to roll back.\n"))
  axlDBTransactionRollback(car(hd2533EditTransactions))
  hd2533EditTransactions = cdr(hd2533EditTransactions)
)
procedure(hd2533FinishChildren(keep)
  while(hd2533EditTransactions
    if(keep then axlDBTransactionCommit(car(hd2533EditTransactions))
      else axlDBTransactionRollback(car(hd2533EditTransactions)))
    hd2533EditTransactions = cdr(hd2533EditTransactions))
)


procedure(hd2533MarkEdit(objects)
  let((expected child)
    expected = hd2533CaptureExpected(objects)
    hd2533EditState = list(hd2533ReportRows hd2533ReportError expected)
    child = axlDBTransactionStart()
    unless(child error("Cannot start an edit transaction.\n"))
    hd2533EditTransactions = cons(child hd2533EditTransactions)
  )
)
procedure(hd2533RecordEdit()
  hd2533UndoStates = cons(hd2533EditState hd2533UndoStates)
  hd2533Changes = hd2533Changes + 1
)
procedure(hd2533SourceRecord(obj)
  let((entry)
    entry = assoc(obj hd2533ViaMap)
    when(entry cadr(entry))
  )
)
procedure(hd2533RemoveProcessedVia(reportRecord)
  let((kept)
    unless(reportRecord error("Processed Via has no report mapping. Cancel session.\n"))
    foreach(record hd2533ReportRows
      unless(equal(record reportRecord) kept = cons(record kept)))
    hd2533ReportRows = reverse(kept)
  )
)
procedure(hd2533Undo()
  let((state verified)
    if(hd2533Changes > 0 then
      unless(hd2533UndoStates && hd2533EditTransactions
        error("Undo history/transaction mismatch. Cancel session.\n"))
      state = car(hd2533UndoStates)
      hd2533Unhighlight()
      axlClearSelSet()
      hd2533RollbackEdit()
      hd2533UndoStates = cdr(hd2533UndoStates)
      hd2533Changes = hd2533Changes - 1
      verified = errset(hd2533VerifyExpected(nth(2 state)) t)
      if(verified && car(verified) then
        hd2533ReportRows = car(state)
        hd2533ReportError = cadr(state)
        hd2533Scan()
        hd2533Notice(hd2533Text(42))
      else
        hd2533UndoFault = t
        hd2533Scan()
        hd2533Notice(hd2533Text(43))
      )
    else hd2533Notice(hd2533Text(44)))
  )
)






procedure(hd2533Action(form)
  if(hd2533Refreshing then t else
  if(hd2533PickBusy || (hd2533UndoFault && form->curField != "cancel") then
    axlMsgPut("Finish/cancel target picking first. If Undo verification failed, use Cancel All.")
  else
  let((result)
    result = errset(
      progn(
      when(member(form->curField '("changeNet" "pickNet")) &&
           hd2533Selected && !hd2533Live(cadr(hd2533Selected))
        hd2533Selected = nil
        hd2533Scan()
        axlMsgPut("DDO251 v0.33: source handle expired; list refreshed. Reselect the source Via.")
      )
      unless(form->curField == "cancel" hd2533CheckUnits())
      case(form->curField
        ("lines" hd2533Pick("lines" t))
        ("vias" hd2533Pick("vias" t))
        ("lineDelete" hd2533DeleteFrom("lines"))
        ("allLines" hd2533DeleteAllLines())
        ("autoNext" hd2533AutoNext = axlFormGetField(form "autoNext"))
        ("viaDelete" hd2533DeleteFrom("vias"))
        ("targetNet" hd2533Target = axlFormGetField(form "targetNet"))
        ("pickNet" hd2533RequestPick(form))
        ("changeNet" hd2533ChangeNet())
        ("undo" hd2533Undo())
        ("manual"
          hd2533PauseLines = nil
          hd2533PauseVias = nil
          foreach(row reverse(hd2533Rows)
            if(caddr(row) == "vias" then
              hd2533PauseVias = cons(car(row) hd2533PauseVias)
            else hd2533PauseLines = cons(car(row) hd2533PauseLines)))
          hd2533PauseLines = reverse(hd2533PauseLines)
          hd2533PauseVias = reverse(hd2533PauseVias)
          hd2533PauseBoard = axlCurrentDesign()
          hd2533ManualRequested = t
          hd2533Keep = t
          hd2533CloseForm(form)
        )
        ("keep"
          hd2533Keep = t
          hd2533CloseForm(form)
        )
        ("cancel"
          hd2533Keep = nil
          hd2533CloseForm(form)
        )
      )
      ) t)
    unless(result
      ; Stop on callback failure. Main unwind cleanup rolls the session back.
      hd2533Keep = nil
      hd2533PickRequested = nil
      hd2533Notice(hd2533Text(45))
      when(hd2533Form
        errset(hd2533CloseForm(hd2533Form) nil)
        hd2533Form = nil
      )
    )
    t
  )
)
)
)

procedure(hd2533Check()
  let((missing)
    hd2533LoadText()
    foreach(fn '(axlUIPopupDefine axlUIPopupSet axlUICmdPopupSet axlShellPost axlUIWPerm axlShell axlCurrentDesign axlDBGetDesignUnits axlDBGetConnect axlFormCreate
      axlFormDisplay axlFormListSelect axlFormListGetSelItems axlFormListDeleteAll
      axlDBTransactionStart
      axlDBTransactionRollback axlDBTransactionCommit axlDeleteObject
      axlGetFindFilter axlSetFindFilter axlVisibleGet axlVisibleSet
      axlVisibleDesign axlVisibleLayer axlFlushDisplay
      axlEnterEvent axlFinishEnterFun axlUIWDisableQuit
      axlChangeNet axlFormGetField axlDBGetProperties axlSingleSelectPoint
      axlHighlightObject axlDehighlightObject axlZoomToDbid)
      unless(getd(fn) missing = cons(fn missing))
    )
    axlMsgPut("DDO251 0.33: no in-session report update; validate on your Allegro version.")
    axlMsgPut("API presence check only; this is NOT a runtime certification.")
    if(missing then
      axlMsgPut(sprintf(nil "Missing APIs: %L" missing))
      nil
    else
      axlMsgPut("Required API symbols found.")
      t
    )
  )
)

procedure(hd2533Run()
  let((hd2533AutoNext hd2533DeleteSucceeded hd2533LineIds hd2533NextLineId
       hd2533UndoStates hd2533EditState
       hd2533EditTransactions hd2533UndoFault
       hd2533Form hd2533Refreshing hd2533UnresolvedSelected hd2533Rows hd2533Lit hd2533Selected hd2533Skipped
       hd2533ManualRequested hd2533Transaction hd2533Changes hd2533Keep visibility enabled buttons keepView
       hd2533ReportRows hd2533ReportError hd2533ViaMap reportRead
       formPath outcome hd2533Target hd2533PickRequested hd2533ResumeSource hd2533PickBusy hd2533Waiting hd2533LastMessage)
    when(hd2533Check() && axlOKToProceed() && axlDBGetDesign()
      hd2533Changes = 0
      hd2533AutoNext = t
      hd2533NextLineId = 0
      visibility = axlVisibleGet()
      enabled = axlGetFindFilter(nil)
      buttons = axlGetFindFilter(t)
      formPath = strcat(hd2533Directory "/ddo251.form")
      unwindProtect(
        progn(
          reportRead = errset(hd2533ReadReport() t)
          unless(reportRead && car(reportRead)
            hd2533ReportRows = nil
            hd2533ViaMap = nil
            hd2533ReportError = hd2533Text(46)
            axlMsgPut(hd2533ReportError))
          hd2533Transaction = axlDBTransactionStart()
          unless(hd2533Transaction error("DDO251 v0.33: transaction start failed.\n"))
          hd2533Target = ""
          hd2533LastMessage = if(hd2533ReportError then hd2533ReportError else
            hd2533Text(47))
          hd2533PickRequested = nil
          hd2533PickBusy = nil
          ; One persistent form for the entire transaction, including target picks.
          hd2533Form = axlFormCreate(gensym() formPath '(e outer) 'hd2533Action t)
          unless(hd2533Form error("DDO251 v0.33: could not create form at %s\n" formPath))
          axlFormSetField(hd2533Form "targetNet" hd2533Target)
          axlFormSetField(hd2533Form "autoNext" t)
          hd2533Scan()
          hd2533Notice(hd2533LastMessage)
          axlFormDisplay(hd2533Form)
          axlUIWDisableQuit(hd2533Form)
          while(hd2533Form
            hd2533WaitForForm()

            when(hd2533Form && hd2533PickRequested
              hd2533PickRequested = nil
              unwindProtect(
                hd2533PickTarget()
                hd2533PickBusy = nil
              )
              when(hd2533Form
                axlFormSetField(hd2533Form "targetNet" hd2533Target)
                if(hd2533Live(hd2533ResumeSource) then
                  hd2533RestoreSource()
                else
                  hd2533ResumeSource = nil
                  hd2533Scan()
                  hd2533Notice(hd2533Text(48))
                )
              )
            )
          )
          hd2533Unhighlight()
          axlClearSelSet()
          if(hd2533Keep then
            hd2533FinishChildren(t)
            axlDBTransactionCommit(hd2533Transaction)
            outcome = "DDO251 v0.33: edits kept in memory. Update shapes/DRC and review before Save."
          else
            hd2533FinishChildren(nil)
            axlDBTransactionRollback(hd2533Transaction)
            outcome = "DDO251 v0.33: session edits rolled back."
          )
          hd2533Transaction = nil
          when(hd2533ManualRequested && hd2533Keep hd2533PauseReady = t)
          keepView = hd2533Keep
          axlMsgPut(outcome)
        )
        progn(
          hd2533Unhighlight()
          axlClearSelSet()
          when(hd2533Transaction
            errset(progn(hd2533FinishChildren(nil) axlDBTransactionRollback(hd2533Transaction)) t))
          when(hd2533Form errset(axlFormClose(hd2533Form) nil))
          ; Successful Close / Keep leaves the current display layers in place.
          ; Cancel/error paths retain the original visibility restoration.
          unless(keepView errset(axlVisibleSet(visibility) t))
          errset(axlSetFindFilter(?enabled enabled ?onButtons buttons) t)
          axlFlushDisplay()
        )
      )
    )
  )
)

; Report snapshot reader. Never evaluates report text as SKILL.
procedure(hd2533BaseName(name)
  upperCase(car(last(parseString(name "/\\"))))
)
procedure(hd2533BoardKey(name)
  let((base n)
    base = hd2533BaseName(name)
    n = strlen(base)
    if(n > 4 && substring(base n - 3 4) == ".BRD" then
      substring(base 1 n - 4) else base)
  )
)
procedure(hd2533Decimal(token)
  let((i ch dots digits valid)
    dots = 0
    digits = 0
    valid = t
    for(i 1 strlen(token)
      ch = substring(token i 1)
      cond(
        (member(ch '("0" "1" "2" "3" "4" "5" "6" "7" "8" "9")) digits = digits + 1)
        (ch == "." dots = dots + 1)
        (i == 1 && member(ch '("-" "+")) t)
        (t valid = nil)
      )
    )
    unless(valid && dots <= 1 && digits > 0 error("Invalid report coordinate: %s\n" token))
    atof(token)
  )
)
; Unit aliases are normalized without changing the design database.
procedure(hd2533UnitName(value)
  unless(stringp(value) error("Missing design/report units.\n"))
  case(lowerCase(value)
    (("mil" "mils") "mils")
    (("in" "inch" "inches") "inches")
    (("um" "micron" "microns" "micrometer" "micrometers") "microns")
    (("mm" "millimeter" "millimeters") "millimeters")
    (("cm" "centimeter" "centimeters") "centimeters")
    (t error("Unsupported units: %s\n" value))
  )
)
procedure(hd2533UnitMM(value)
  case(hd2533UnitName(value)
    ("mils" 0.0254)
    ("inches" 25.4)
    ("microns" 0.001)
    ("millimeters" 1.0)
    ("centimeters" 10.0)
  )
)
procedure(hd2533CheckUnits()
  unless(hd2533AutoUnits &&
    hd2533UnitName(car(axlDBGetDesignUnits())) == hd2533AutoUnits
    error("Design units changed since report generation. Close and reopen cleanup.\n"))
  t
)

procedure(hd2533Tolerance(token)
  let((parts digits value i)
    parts = parseString(token ".")
    digits = if(length(parts) == 2 then strlen(cadr(parts)) else 0)
    value = 0.500001
    for(i 1 digits value = value / 10.0)
    value
  )
)
; Trim only outer whitespace; preserve spaces inside net/layer names.
procedure(hd2533Trim(text)
  let((first lastIndex)
    first = 1 lastIndex = strlen(text)
    while(first <= lastIndex && member(substring(text first 1) '(" " "\t" "\r" "\n"))
      first = first + 1)
    while(lastIndex >= first && member(substring(text lastIndex 1) '(" " "\t" "\r" "\n"))
      lastIndex = lastIndex - 1)
    if(first > lastIndex then "" else substring(text first lastIndex - first + 1))
  )
)

; Parse from the coordinate pair outward, never split a net name on spaces.
; Padstack is the final whitespace-delimited token before the coordinates.
procedure(hd2533ParseViaRow(line)
  let((i ch openPos closePos prefix splitPos netName padName coords suffix layers slashCount)
    for(i 1 strlen(line)
      ch = substring(line i 1)
      when(ch == "(" openPos = i)
      when(ch == ")" closePos = i))
    unless(openPos && closePos && openPos > 1 && closePos > openPos + 1 && closePos < strlen(line)
      error("Invalid Via report coordinate brackets: %s\n" line))
    coords = parseString(substring(line openPos + 1 closePos - openPos - 1) " \t,")
    unless(length(coords) == 2
      error("Expected two Via report coordinates: %s\n" line))
    prefix = hd2533Trim(substring(line 1 openPos - 1))
    splitPos = strlen(prefix)
    while(splitPos > 0 && !member(substring(prefix splitPos 1) '(" " "\t"))
      splitPos = splitPos - 1)
    unless(splitPos > 1 && splitPos < strlen(prefix)
      error("Missing Net or Padstack in Via report row: %s\n" line))
    netName = hd2533Trim(substring(prefix 1 splitPos - 1))
    padName = hd2533Trim(substring(prefix splitPos + 1))
    suffix = hd2533Trim(substring(line closePos + 1))
    slashCount = 0
    for(i 1 strlen(suffix)
      when(substring(suffix i 1) == "/" slashCount = slashCount + 1))
    layers = parseString(suffix "/")
    unless(netName != "" && padName != "" && slashCount == 1 && length(layers) == 2
      error("Invalid Net/Padstack/layer span in Via report row: %s\n" line))
    layers = list(hd2533Trim(car(layers)) hd2533Trim(cadr(layers)))
    unless(car(layers) != "" && cadr(layers) != ""
      error("Empty layer name in Via report row: %s\n" line))
    list(netName padName hd2533Decimal(car(coords)) * hd2533ReportScale
      hd2533Decimal(cadr(coords)) * hd2533ReportScale
      car(layers) cadr(layers) hd2533Tolerance(car(coords)) * hd2533ReportScale
      hd2533Tolerance(cadr(coords)) * hd2533ReportScale)
  )
)

procedure(hd2533ReadReport()
  let((port line words active seen finished records drawing expected layers record units reportUnits hd2533ReportScale)
    hd2533ReportRows = nil
    hd2533ReportError = nil
    hd2533CheckUnits()
    units = hd2533AutoUnits
    reportUnits = hd2533AutoReportUnits
    hd2533ReportScale = hd2533UnitMM(reportUnits) / hd2533UnitMM(units)
    port = infile(strcat(hd2533Directory "/_ddo251_auto_v033.txt"))
    unless(port error("Automatic report file missing. Replay may have stopped; capture Command output.\n"))
    unwindProtect(
      while(gets(line port)
        cond(
          (rexMatchp("Drawing[ ]*:" line)
            words = parseString(line " \t\r\n()")
            drawing = car(last(words)))
          (rexMatchp("<< Dangling Vias >>" line) active = t seen = t)
          (rexMatchp("<<" line)
            when(active finished = t)
            active = nil)
          (rexMatchp("Total dangling vias:" line)
            words = parseString(line " \t\r\n")
            expected = hd2533Decimal(car(last(words))))
          (active
            words = parseString(line " \t\r\n()")
            when(words && !rexMatchp("^---" car(words)) &&
                 !(car(words) == "Net" && cadr(words) == "Padstack" &&
                   nth(2 words) == "Location" && nth(3 words) == "Layers")
              record = hd2533ParseViaRow(line)
              when(member(record records) error("Duplicate Via report row: %s\n" line))
              records = cons(record records)
            )
          )
        )
      )
      close(port)
    )
    ; A zero-count Summary may omit the empty Dangling Vias section.
    unless(numberp(expected) && expected == length(records) &&
           ((expected == 0 && !records) || (seen && finished))
      axlMsgPut(sprintf(nil "Report validation: section=%L, ended=%L, Summary=%L, rows=%d."
        seen finished expected length(records)))
      error("Missing/truncated report or Summary count mismatch. Via report unavailable.\n"))
    unless(drawing && hd2533BoardKey(drawing) == hd2533BoardKey(axlCurrentDesign())
      error("Report Drawing does not match the open board. No report Vias loaded.\n"))
    hd2533CheckUnits()
    hd2533ReportRows = reverse(records)
    axlMsgPut(sprintf(nil "Imported %d Dangling Vias for %s; design=%s report=%s scale=%g."
      length(records) drawing units reportUnits hd2533ReportScale))
    t
  )
)
; Layer endpoints identify a span in either order. No geometric/net checks are relaxed.
procedure(hd2533SpanMatches(span firstLayer lastLayer)
  let((startLayer endLayer)
    if(length(span) == 2 then
      startLayer = car(last(parseString(car(span) "/")))
      endLayer = car(last(parseString(cadr(span) "/")))
      (startLayer == firstLayer && endLayer == lastLayer) ||
        (startLayer == lastLayer && endLayer == firstLayer)
    else nil)
  )
)
procedure(hd2533Matches(obj record)
  let((span xy)
    span = obj->startEnd
    xy = obj->xy
    obj->objType == "via" &&
      hd2533ReportNetMatches(obj nth(0 record)) && obj->name == nth(1 record) &&
      hd2533SpanMatches(span nth(4 record) nth(5 record)) &&
      abs(xCoord(xy) - nth(2 record)) <= nth(6 record) &&
      abs(yCoord(xy) - nth(3 record)) <= nth(7 record)
  )
)
procedure(hd2533ReportCandidate(obj)
  let((found)
    foreach(pair hd2533ViaMap
      when(car(pair) == obj && hd2533Matches(obj cadr(pair)) found = t))
    if(found then "Native report snapshot" else nil)
  )
)
; Diagnostic only: nearest position never authorizes an edit.
procedure(hd2533MismatchDetail(obj record)
  let((span xy detail)
    span = obj->startEnd
    xy = obj->xy
    detail = sprintf(nil "Nearby candidate XY %L; delta=(%g %g), tolerance=(%g %g)."
      xy abs(xCoord(xy) - nth(2 record)) abs(yCoord(xy) - nth(3 record))
      nth(6 record) nth(7 record))
    unless(hd2533ReportNetMatches(obj nth(0 record))
      detail = strcat(detail sprintf(nil " Net: expected %L, raw name=%L, net reference=%L."
        nth(0 record) if(obj->net then obj->net->name else nil) obj->net)))
    when(obj->name != nth(1 record)
      detail = strcat(detail sprintf(nil " Padstack: expected %s, got %s."
        nth(1 record) obj->name)))
    unless(hd2533SpanMatches(span nth(4 record) nth(5 record))
      detail = strcat(detail sprintf(nil " Span: expected %s/%s, got %L."
        nth(4 record) nth(5 record) span)))
    when(obj->symbolEtch detail = strcat(detail " Symbol etch Via: allowed when uniquely matched."))
    detail
  )
)
procedure(hd2533ReportLabel(record index state)
  sprintf(nil "%s | %s | (%g %g) | %s/%s | #%d | %s"
    nth(0 record) nth(1 record) nth(2 record) nth(3 record)
    nth(4 record) nth(5 record) index state)
)
; Spatial index narrows candidates only; Matches remains the final authority.
procedure(hd2533CellKey(x y cellSize)
  sprintf(nil "%d:%d" floor(x / cellSize) floor(y / cellSize))
)
procedure(hd2533IndexVia(obj spatial cellSize)
  let((xy key)
    xy = obj->xy
    key = hd2533CellKey(xCoord(xy) yCoord(xy) cellSize)
    spatial[key] = cons(obj spatial[key])
    t
  )
)

procedure(hd2533ScanReportVias()
  if(hd2533ReportError then
    hd2533ViaMap = nil
    axlFormListDeleteAll(hd2533Form "vias")
    axlMsgPut( "Report unavailable (not zero). Lines remain available.")
  else hd2533ScanReportViasBody())
)
procedure(hd2533ScanReportViasBody()
  let((objects matches result labels label index missing ambiguous failures
       entries used obj nearest distance best detail status matched reason
       spatial cellSize candidates key baseX baseY comparisons)
    hd2533ViaMap = nil
    index = 0 missing = 0 ambiguous = 0 failures = 0 matched = 0
    axlFormListDeleteAll(hd2533Form "vias")
    objects = if(hd2533ReportRows then hd2533Collect("vias") else nil)
    ; A cell is at least twice the largest rounding tolerance in this report.
    ; Every possible exact match is therefore in this cell or a neighbor.
    cellSize = 0.000001
    comparisons = 0
    foreach(record hd2533ReportRows
      cellSize = max(cellSize 2.0 * nth(6 record) 2.0 * nth(7 record)))
    spatial = makeTable('ddoViaCells nil)
    foreach(candidate objects
      result = errset(hd2533IndexVia(candidate spatial cellSize) t)
      unless(result && car(result) failures = failures + 1))
    foreach(record hd2533ReportRows
      index = index + 1
      matches = nil nearest = nil best = nil
      candidates = nil
      baseX = floor(nth(2 record) / cellSize)
      baseY = floor(nth(3 record) / cellSize)
      for(dx -1 1
        for(dy -1 1
          key = sprintf(nil "%d:%d" baseX + dx baseY + dy)
          foreach(candidate spatial[key] candidates = cons(candidate candidates))))
      foreach(candidate candidates
        comparisons = comparisons + 1
        result = errset(hd2533Matches(candidate record) t)
        if(result then
          when(car(result) matches = cons(candidate matches))
        else failures = failures + 1)
        result = errset(
          abs(xCoord(candidate->xy) - nth(2 record)) +
          abs(yCoord(candidate->xy) - nth(3 record)) nil)
        when(result && numberp(car(result))
          distance = car(result)
          when(!best || distance < best
            best = distance nearest = candidate))
      )
      obj = nil detail = "" status = ""
      cond(
        (!matches
          missing = missing + 1
          status = hd2533Text(49)
          if(nearest then
            result = errset(hd2533MismatchDetail(nearest record) t)
            detail = if(result then car(result) else hd2533Text(50))
          else detail = hd2533Text(51))
          detail = strcat(hd2533Text(52) detail)
          axlMsgPut(sprintf(nil "Report Via #%d %L: %s" index record detail)))
        (length(matches) > 1
          ambiguous = ambiguous + 1
          status = hd2533Text(53)
          detail = sprintf(nil hd2533Text(54) length(matches)))
        (t obj = car(matches))
      )
      entries = cons(list(index obj record status detail) entries)
    )
    axlMsgPut(sprintf(nil "Via scan: %d board Vias, %d report rows, %d exact comparisons, %d query errors."
      length(objects) length(hd2533ReportRows) comparisons failures))
    foreach(entry reverse(entries)
      obj = cadr(entry)
      reason = nth(4 entry)
      if(failures > 0 then
        obj = nil
        label = hd2533ReportLabel(nth(2 entry) car(entry) hd2533Text(55))
        reason = hd2533Text(56)
      else
        if(obj then
          when(member(obj used)
            error("Multiple report rows resolve to one Via. Close and regenerate report.\n"))
          used = cons(obj used)
          matched = matched + 1
          label = hd2533Label(obj "vias" car(entry) "Native report snapshot")
          hd2533ViaMap = cons(list(obj nth(2 entry)) hd2533ViaMap)
          reason = "Native report snapshot"
        else
          label = hd2533ReportLabel(nth(2 entry) car(entry) nth(3 entry))
        )
      )
      labels = cons(label labels)
      hd2533Rows = cons(list(label obj "vias" reason) hd2533Rows)
    )
    when(labels axlFormSetField(hd2533Form "vias" reverse(labels)))
    if(failures > 0 then
      hd2533Skipped = hd2533Skipped + failures
      axlMsgPut( "Via query errors: report rows are read-only. See Command.")
    else
      axlMsgPut(
        sprintf(nil "Review %d | Matched %d | Unmatched %d | Ambiguous %d"
          length(hd2533ReportRows) matched missing ambiguous))
    )
  )
)

; Native report replay completes before starting the interactive editor.
; Replay contains no form or interactive event loop.
procedure(hd2533Launch()
  let((port result scriptPath reportPath)
    hd2533LoadText()
    cond(
      (boundp('hd2511Active) && hd2511Active
        axlMsgPut("v0.11 is still active. Run ddo251_recover_v033 before starting v0.33."))
      (boundp('hd2512Active) && hd2512Active
        axlMsgPut("v0.12 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2513Active) && hd2513Active
        axlMsgPut("v0.13 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2514Active) && hd2514Active
        axlMsgPut("v0.14 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2515Active) && hd2515Active
        axlMsgPut("v0.15 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2516Active) && hd2516Active
        axlMsgPut("v0.16 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2517Active) && hd2517Active
        axlMsgPut("v0.17 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2518Active) && hd2518Active
        axlMsgPut("v0.18 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2519Active) && hd2519Active
        axlMsgPut("v0.19 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2520Active) && hd2520Active
        axlMsgPut("v0.20 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2521Active) && hd2521Active
        axlMsgPut("v0.21 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2522Active) && hd2522Active
        axlMsgPut("v0.22 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2523Active) && hd2523Active
        axlMsgPut("v0.23 is still active. Close / Keep before starting v0.33."))
      (boundp('hd2524Active) && hd2524Active
        axlMsgPut("v0.24 is still active. Close it before starting v0.33."))
      (boundp('hd2525Active) && hd2525Active
        axlMsgPut("v0.25 is still active. Close it before starting v0.33."))
      (boundp('hd2526Active) && hd2526Active
        axlMsgPut("v0.26 is still active. Close it before starting v0.33."))
      (boundp('hd2527Active) && hd2527Active
        axlMsgPut("v0.27 is still active. Close it before starting v0.33."))
      (boundp('hd2528Active) && hd2528Active
        axlMsgPut("v0.28 is still active. Close it before starting v0.33."))
      (boundp('hd2529Active) && hd2529Active
        axlMsgPut("v0.29 is still active. Close / Keep or Cancel All before starting v0.33."))
      (boundp('hd2530Active) && hd2530Active
        axlMsgPut("Close the v0.30 cleanup session before loading this release."))
      (boundp('hd2531Active) && hd2531Active
        axlMsgPut("Close the v0.31 cleanup session before starting v0.33."))
      (boundp('hd2532Active) && hd2532Active
        axlMsgPut("Close the v0.32 cleanup session before starting v0.33."))
      (hd2533Active
        axlMsgPut("Cleanup is already open. Use Close / Keep or Cancel All first."))
      (!axlDBGetDesign() axlMsgPut("Open a board before running cleanup."))
      (!axlOKToProceed() axlMsgPut(hd2533Text(57)))
      (t
        hd2533AutoPending = nil
        hd2533ReplayDone = nil
        scriptPath = strcat(hd2533Directory "/_ddo251_auto_v033.scr")
        reportPath = strcat(hd2533Directory "/_ddo251_auto_v033.txt")
        result = errset(
          progn(
            unless(hd2533Check() error("Required APIs are missing.\n"))
            ; Only remove this version's generated cache, never the user's report.
            when(isFile(reportPath) deleteFile(reportPath))
            when(isFile(reportPath)
              error("Cannot replace generated report cache: %s\n" reportPath))
            ; Reject an unsafe path before inserting it in replay commands.
            when(rexMatchp("[\"\r\n]" hd2533Directory)
              error("Unsupported quote/newline in installation directory.\n"))
            port = outfile(scriptPath "w")
            unless(port error("Cannot write startup script in %s\n" hd2533Directory))
            unwindProtect(
              progn(
                fprintf(port "scriptmode +w -i\n")
                fprintf(port "setwindow pcb\n")
                fprintf(port "reports 'Dangling Lines, Via and Antenna Report'\n")
                fprintf(port "setwindow text\n")
                fprintf(port "save\n")
                fprintf(port "fillin \"%s\"\n" reportPath)
                fprintf(port "setwindow text\n")
                fprintf(port "close\n")
                fprintf(port "setwindow pcb\n")
                fprintf(port "scriptmode -i\n")
                fprintf(port "ddo251_report_ready_v033\n")
              )
              close(port)
            )
            hd2533AutoUnits = hd2533UnitName(car(axlDBGetDesignUnits()))
            ; Native report has no units header: auto follows generation-time design units.
            ; An explicit override is available only for a verified report-unit difference.
            hd2533AutoReportUnits = if(hd2533ReportUnits then
              hd2533UnitName(hd2533ReportUnits) else hd2533AutoUnits)
            hd2533AutoBoard = axlCurrentDesign()
            axlMsgPut("DDO251 v0.33: generating native report, then opening cleanup...")
            axlShell(sprintf(nil "replay \"%s\"" scriptPath))
            ; The marker cannot open a form. The replay must return first.
            unless(hd2533ReplayDone && isFile(reportPath)
              error("Report replay did not finish. No cleanup session started.\n"))
            hd2533CheckUnits()
            hd2533AutoPending = t
            axlShell("ddo251_open_v033")
            t
          ) t)
        unless(result
          hd2533AutoPending = nil
          axlMsgPut("Automatic startup failed. No cleanup edit started. Capture Command output."))
      )
    )
  )
)

; Last replay command only marks completion and returns immediately.
procedure(hd2533ReportReady()
  hd2533ReplayDone = t
)

; Called by the launcher only after replay has returned.
procedure(hd2533Open()
  cond(
    (hd2533Active axlMsgPut("Cleanup is already open."))
    (!hd2533AutoPending
      axlMsgPut("Start with ddo251 to generate a fresh report first."))
    (t
      hd2533AutoPending = nil
      if(hd2533AutoBoard != axlCurrentDesign() then
        axlMsgPut("Board changed during report generation. Run ddo251 again.")
      else
        hd2533ClosePause()
        hd2533PauseReady = nil
        hd2533Active = t
        unwindProtect(
          hd2533Run()
          hd2533Active = nil
        )
        when(hd2533PauseReady axlShellPost("ddo251_pause_v033"))
      )
    )
  )
)

; General recovery runs inside the active event wait's dynamic scope.
; Request the existing Cancel All path, never clear Active while a transaction lives.
procedure(hd2533Recover()
  cond(
    (boundp('hd2513PickBusy) && hd2513PickBusy
      axlMsgPut("Cancel the v0.13 target pick before recovery."))
    (boundp('hd2514PickBusy) && hd2514PickBusy
      axlMsgPut("Cancel the v0.14 target pick before recovery."))
    (boundp('hd2515PickBusy) && hd2515PickBusy
      axlMsgPut("Cancel the v0.15 target pick before recovery."))
    (boundp('hd2516PickBusy) && hd2516PickBusy
      axlMsgPut("Cancel the v0.16 target pick before recovery."))
    (boundp('hd2517PickBusy) && hd2517PickBusy
      axlMsgPut("Cancel the v0.17 target pick before recovery."))
    (boundp('hd2518PickBusy) && hd2518PickBusy
      axlMsgPut("Cancel the v0.18 target pick before recovery."))
    (boundp('hd2533PickBusy) && hd2533PickBusy
      axlMsgPut("Cancel the active target pick first, then run recovery again."))
    (boundp('hd2511Form) && hd2511Form && getd('hd2511CloseForm)
      hd2511Keep = nil
      hd2511PickRequested = nil
      axlMsgPut("Closing hidden v0.11 session; its edits will roll back through normal cleanup.")
      hd2511CloseForm(hd2511Form))
    (boundp('hd2512Form) && hd2512Form && getd('hd2512CloseForm)
      hd2512Keep = nil
      hd2512PickRequested = nil
      axlMsgPut("Closing v0.12 session through its normal Cancel All path.")
      hd2512CloseForm(hd2512Form))
    (boundp('hd2513Form) && hd2513Form && getd('hd2513CloseForm)
      hd2513Keep = nil
      hd2513PickRequested = nil
      hd2513CloseForm(hd2513Form))
    (boundp('hd2514Form) && hd2514Form && getd('hd2514CloseForm)
      hd2514Keep = nil
      hd2514PickRequested = nil
      hd2514CloseForm(hd2514Form))
    (boundp('hd2515Form) && hd2515Form && getd('hd2515CloseForm)
      hd2515Keep = nil
      hd2515PickRequested = nil
      hd2515CloseForm(hd2515Form))
    (boundp('hd2516Form) && hd2516Form && getd('hd2516CloseForm)
      hd2516Keep = nil
      hd2516PickRequested = nil
      hd2516CloseForm(hd2516Form))
    (boundp('hd2517Form) && hd2517Form && getd('hd2517CloseForm)
      hd2517Keep = nil
      hd2517PickRequested = nil
      hd2517CloseForm(hd2517Form))
    (boundp('hd2518Form) && hd2518Form && getd('hd2518CloseForm)
      hd2518Keep = nil
      hd2518PickRequested = nil
      hd2518CloseForm(hd2518Form))
    (boundp('hd2533Form) && hd2533Form
      hd2533Keep = nil
      hd2533PickRequested = nil
      axlMsgPut("Closing v0.33 session; its edits will roll back through normal cleanup.")
      hd2533CloseForm(hd2533Form))
    (t axlMsgPut("No active v0.11/v0.33 form found. No transaction was changed."))
  )
)


; CP950 text is read as data, never evaluated. Source remains ASCII.
procedure(hd2533LoadText()
  let((port line entries)
    port = infile(strcat(hd2533Directory "/ddo251_zh.txt"))
    unless(port error("Missing ddo251_zh.txt in installation directory.\n"))
    unwindProtect(
      while(gets(line port)
        line = buildString(parseString(line "\r\n") "")
        entries = cons(line entries))
      close(port))
    hd2533Texts = reverse(entries)
    unless(length(hd2533Texts) == 64 error("Wrong translation file version.\n"))
    t
  )
)
procedure(hd2533Text(index) nth(index hd2533Texts))

procedure(hd2533ClosePause()
  when(hd2533PauseForm
    errset(axlFormClose(hd2533PauseForm) nil)
    hd2533PauseForm = nil)
)
procedure(hd2533PauseAction(form)
  case(form->curField
    ("resume"
      if(hd2533PauseBoard != axlCurrentDesign() then
        axlFormSetField(form "pauseStatus" hd2533Text(58))
      else
        axlFormSetField(form "pauseStatus" hd2533Text(59))
        axlShellPost("ddo251")))
    ("closePause" hd2533ClosePause())
  )
  t
)
procedure(hd2533ShowPause()
  when(hd2533PauseReady && !hd2533Active
    hd2533PauseReady = nil
    hd2533ClosePause()
    hd2533PauseForm = axlFormCreate(gensym()
      strcat(hd2533Directory "/ddo251_pause.form") '(e outer) 'hd2533PauseAction t)
    when(hd2533PauseForm
      axlUIWPerm(hd2533PauseForm t)
      axlUIWDisableQuit(hd2533PauseForm)
      when(hd2533PauseLines axlFormSetField(hd2533PauseForm "lines" hd2533PauseLines))
      when(hd2533PauseVias axlFormSetField(hd2533PauseForm "vias" hd2533PauseVias))
      axlFormSetField(hd2533PauseForm "pauseStatus" hd2533Text(60))
      axlFormDisplay(hd2533PauseForm))
    hd2533PauseLines = nil
    hd2533PauseVias = nil
  )
)

; Edit only this directory if you install somewhere else.
hd2533Directory = "C:/skill"
; nil: native report follows the design units captured at each launch.
; Set a string only when the actual report units were independently verified.
hd2533ReportUnits = nil
hd2533AutoUnits = nil
hd2533AutoReportUnits = nil
unless(boundp('hd2533PauseForm) hd2533PauseForm = nil)
unless(boundp('hd2533PauseReady) hd2533PauseReady = nil)
axlCmdRegister("ddo251_pause_v033" 'hd2533ShowPause ?cmdType "general")
axlCmdRegister("ddo251_recover_v033" 'hd2533Recover ?cmdType "general")
axlCmdRegister("ddo251_check_v033" 'hd2533Check ?cmdType "general")
unless(boundp('hd2533Active) hd2533Active = nil)
unless(boundp('hd2533AutoPending) hd2533AutoPending = nil)
axlCmdRegister("ddo251_report_ready_v033" 'hd2533ReportReady ?cmdType "general")
axlCmdRegister("ddo251_open_v033" 'hd2533Open ?cmdType "interactive")
axlCmdRegister("ddo251" 'hd2533Launch ?cmdType "general")
printf("DDO251 0.33 loaded. Commands: ddo251_check_v033, ddo251\n")
