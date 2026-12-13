const vscode = require("vscode");
const fs = require("node:fs/promises");
const {TextDecoder} = require("node:util");
const {randomBytes} = require("node:crypto");
const PAGE = 500;

function dialect(text, file) {
    if (/\.(tsv|tab)$/i.test(file)) return "\t";
    const scores = [",", "\t", ";", "|"].map(sep => {
        const counts = []; let quoted = false, count = 0, fieldStart = true;
        for (let i = 0; i < text.length && counts.length < 12; i++) {
            const ch = text[i];
            if (ch === '"' && (quoted || fieldStart)) {
                if (quoted && text[i + 1] === '"') i++;
                else quoted = !quoted;
            } else if (!quoted && ch === sep) { count++; fieldStart = true; continue; }
            else if (!quoted && (ch === "\n" || ch === "\r")) {
                counts.push(count); count = 0; fieldStart = true;
                if (ch === "\r" && text[i + 1] === "\n") i++;
                continue;
            }
            fieldStart = false;
        }
        if (!counts.length) counts.push(count);
        const first = counts[0];
        return [sep, first ? counts.filter(x => x === first).length / counts.length * Math.log2(1 + first) : 0];
    });
    return scores.sort((a, b) => b[1] - a[1])[0][0];
}

// One byte offset and physical line number per page. Quoted line breaks stay in their record.
async function scan(handle, format, separator, alive, onPage) {
    const {unit, offset, big, size} = format;
    const buf = Buffer.alloc(1024 * 1024);
    let pos = offset, line = 1, records = 0, rowStart = offset;
    let quoted = false, fieldStart = true, pendingCR = false, previousClosingQuote = false;
    function endLine(next) {
        line++; previousClosingQuote = false;
        if (!quoted) {
            records++; fieldStart = true; rowStart = next;
            if (records % PAGE === 0 && next < size) onPage(next, line);
        }
    }
    while (pos < size && alive()) {
        const {bytesRead} = await handle.read(buf, 0, Math.min(buf.length, size - pos), pos);
        if (!bytesRead) break;
        for (let i = 0; i + unit <= bytesRead; i += unit) {
            const ch = unit === 1 ? buf[i] : big ? buf.readUInt16BE(i) : buf.readUInt16LE(i);
            const here = pos + i;
            if (pendingCR) {
                pendingCR = false;
                endLine(ch === 10 ? here + unit : here);
                if (ch === 10) continue;
            }
            if (ch === 13) {pendingCR = true; continue;}
            if (ch === 10) {endLine(here + unit); continue;}
            if (ch === 34 && (quoted || fieldStart || previousClosingQuote)) {
                const previous = quoted;
                quoted = !quoted; previousClosingQuote = previous; fieldStart = false;
            } else {
                previousClosingQuote = false;
                fieldStart = !quoted && ch === separator.charCodeAt(0);
            }
        }
        pos += bytesRead;
        if (bytesRead < unit) break;
    }
    if (pendingCR) endLine(pos);
    if (rowStart < pos) {records++; return {lines:line,records};}
    return {lines:Math.max(1,line-1),records};
}

async function resolve(doc, panel, ctx) {
    const web = panel.webview;
    const media = vscode.Uri.joinPath(ctx.extensionUri, "media");
    web.options = {enableScripts:true, localResourceRoots:[media]};
    let closed = false, generation = 0, request = 0, state, refreshTimer;
    const post = data => !closed && web.postMessage(data);
    async function sendPage(page, target) {
        const data = state;
        if (!data || page < 0 || page >= data.pages.length) return;
        const upper = data.pages[page+1]?.offset ?? (data.done ? data.format.size : undefined);
        if (upper === undefined) return;
        const serial = ++request, entry = data.pages[page];
        const len = upper - entry.offset;
        if (len > 32 * 1024 * 1024) throw Error("这一页包含超长记录，请使用“编辑原文”打开。");
        const buf = Buffer.alloc(len);
        let got = 0;
        while (got < len) {
            const part = await data.handle.read(buf, got, len-got, entry.offset+got);
            if (!part.bytesRead) break;
            got += part.bytesRead;
        }
        if (state !== data || serial !== request || closed) return;
        const text = new TextDecoder(data.format.encoding,{ignoreBOM:true}).decode(buf.subarray(0,got));
        post({type:"page",page,line:entry.line,sep:data.sep,text,target, pages:data.done ? data.pages.length : null,lines:data.total});
    }
    async function open() {
        const id=++generation, old=state;
        state=undefined;
        if (old) await old.handle.close().catch(()=>{});
        if(closed || id!==generation) return;
        const h=await fs.open(doc.uri.fsPath,"r");
        if(closed || id!==generation){await h.close();return;}
        const data=state={handle:h,pages:[{line:1,offset:0}],done:false};
        const size=(await h.stat()).size, head=Buffer.alloc(Math.min(65536,size));
        await h.read(head,0,head.length,0);
        const le=head[0]===255&&head[1]===254, big=head[0]===254&&head[1]===255;
        const offset=le||big?2:head[0]===239&&head[1]===187&&head[2]===191?3:0;
        data.format={unit:le||big?2:1, encoding:le?"utf-16le":big?"utf-16be":"utf-8",offset,big,size};
        data.pages[0].offset=offset;
        data.sep=dialect(new TextDecoder(data.format.encoding).decode(head),doc.uri.fsPath);
        let initial;
        const stats=await scan(h,data.format,data.sep,()=>!closed&&state===data,(pos,line)=>{
            data.pages.push({offset:pos,line});
            if (data.pages.length===2) initial=sendPage(0).catch(report);
        });
        if(closed||state!==data) return;
        data.done=true;data.total=stats.lines;
        if(initial) await initial; else await sendPage(0);
        post({type:"indexed",pages:data.pages.length,lines:data.total});
    }
    const report=e=>{if(!closed&&e.code!=="EBADF")post({type:"error",message:String(e.message||e)});};
    const listener=web.onDidReceiveMessage(m=>{
        if(m?.type==="ready") return open().catch(report);
        if(m?.type==="source") return vscode.commands.executeCommand("vscode.openWith",doc.uri,"default");
        if(!state?.done) return;
        if(m.type==="page" && Number.isSafeInteger(m.page)) return sendPage(m.page).catch(report);
        if(m.type==="line" && Number.isSafeInteger(m.line)){
            const n=Math.max(1,Math.min(state.total,m.line));
            let a=0,b=state.pages.length;
            while(a+1<b){const k=Math.floor((a+b)/2);if(state.pages[k].line<=n)a=k;else b=k;}
            return sendPage(a,n).catch(report);
        }
    });
    const watch=vscode.workspace.createFileSystemWatcher(new vscode.RelativePattern(vscode.Uri.joinPath(doc.uri,".."), "*"));
    function changed(uri){if(uri.toString()===doc.uri.toString()){clearTimeout(refreshTimer);refreshTimer=setTimeout(()=>open().catch(report),200);}}
    watch.onDidChange(changed);watch.onDidCreate(changed);
    panel.onDidDispose(()=>{closed=true;generation++;clearTimeout(refreshTimer);listener.dispose();watch.dispose();state?.handle.close().catch(()=>{});});
    const nonce=randomBytes(16).toString("hex"), script=web.asWebviewUri(vscode.Uri.joinPath(media,"raw.js")), css=web.asWebviewUri(vscode.Uri.joinPath(media,"raw.css"));
    web.html=(await fs.readFile(vscode.Uri.joinPath(media,"raw.html").fsPath,"utf8"))
       .replaceAll("__NONCE__",nonce).replaceAll("__CSP__",web.cspSource).replace("__SCRIPT__",script.toString()).replace("__CSS__",css.toString());
}
exports.activate=ctx=>ctx.subscriptions.push(vscode.window.registerCustomEditorProvider("localCsv.source",{
    openCustomDocument:uri=>({uri,dispose(){}}),
    resolveCustomEditor:(doc,panel)=>resolve(doc,panel,ctx)
},{webviewOptions:{retainContextWhenHidden:true}}));
exports.scan=scan;
exports.dialect=dialect;
