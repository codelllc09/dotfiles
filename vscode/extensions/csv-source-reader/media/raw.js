(() => {
    const api = acquireVsCodeApi(), $ = id => document.getElementById(id);
    const list=$("lines"), ruler=$("ruler"), viewport=$("viewport");
    const context=document.createElement("canvas").getContext("2d");
    const widths=[]; let rows=[], current=0, start=1, pages=null, total=null;
    function split(text, sep) {
        const result=[]; let pieces=[], col=0, from=0, quoted=false, first=true;
        function piece(to, delimiter) {
            pieces.push({col, text:text.slice(from,to), delimiter});
        }
        for(let i=0;i<text.length;i++) {
            const c=text[i];
            if(c==='"' && (quoted || first)) {
                if(quoted && text[i+1]==='"') i++; else quoted=!quoted;
                first=false;
            } else if(c==="\r" || c==="\n") {
                piece(i,"");const eol=c==="\r" && text[i+1]==="\n" ? "\r\n":c;
                result.push({pieces,eol});pieces=[];
                i+=eol.length-1;from=i+1;
                if(!quoted){col=0;first=true;}
            } else if(!quoted && c===sep) {
                piece(i,c);col++;from=i+1;first=true;
            } else first=false;
        }
        if(from<text.length || pieces.length || (text.length && !/[\r\n]$/.test(text))){
            piece(text.length,"");result.push({pieces,eol:""});
        }
        return result;
    }
    function measure(text, unit) {
        if(/^[\x20-\x7e\t]*$/.test(text))return text.length;
        return Math.ceil(context.measureText(text.replace(/\t/g," ")).width/unit - .02);
    }
    function span(col) {
        const el=document.createElement("span");el.className="field";
        el.style.color="var(--c"+(col%11)+")";el.style.width=widths[col]+"ch";
        return el;
    }
    function draw(target) {
        const style=getComputedStyle(viewport);
        context.font=style.fontSize+" "+style.fontFamily;
        const unit=context.measureText("0").width || 8;
        for(const row of rows)for(const part of row.pieces){
            const w=measure(part.text+part.delimiter,unit)+2;
            widths[part.col]=Math.max(widths[part.col]||0,w,String(part.col+1).length+2);
        }
        ruler.replaceChildren(...widths.map((_,i)=>{const el=span(i);el.textContent=String(i+1);return el;}));
        const fragment=document.createDocumentFragment();
        for(let i=0;i<rows.length;i++) {
            const el=document.createElement("div");el.className="line"+(start+i===1?" header":"");el.dataset.n=String(start+i);
            const parts=rows[i].pieces;
            for(const p of parts){
                const field=span(p.col);
                if(p===parts[0]&&p.col)field.style.marginInlineStart=widths.slice(0,p.col).reduce((a,b)=>a+b,0)+"ch";
                field.append(document.createTextNode(p.text));
                if(p.delimiter){const sep=document.createElement("span");sep.className="separator";sep.textContent=p.delimiter;field.append(sep);}
                el.append(field);
            }
            fragment.append(el);
        }
        list.replaceChildren(fragment);viewport.scrollTop=0;
        if(target){const line=list.querySelector('[data-n="'+target+'"]');if(line){line.classList.add("targeted");viewport.scrollTop=Math.max(0,line.offsetTop-ruler.offsetHeight);}}
        updateStatus();
    }
    function updateStatus(){
        document.body.style.setProperty("--gutter",Math.max(3,String(total??(start+rows.length)).length+1)+"ch");
        const last=start+rows.length-1;
        $("position").textContent=rows.length ? start.toLocaleString()+"–"+last.toLocaleString()+" 行"+(total===null?" · 正在索引":" / "+total.toLocaleString()+" 行") : "空文件";
        $("prev").disabled=!pages||current<=0;$("next").disabled=!pages||current+1>=pages;$("target").disabled=!pages;
    }
    $("prev").onclick=()=>api.postMessage({type:"page",page:current-1});
    $("next").onclick=()=>api.postMessage({type:"page",page:current+1});
    $("edit").onclick=()=>api.postMessage({type:"source"});
    $("jump").onsubmit=e=>{e.preventDefault();const line=Number($("target").value.replace(/[,， ]/g,""));if(Number.isSafeInteger(line)&&line>0)api.postMessage({type:"line",line});};
    document.addEventListener("copy", e=>{
        const sel=getSelection();if(!sel.rangeCount||sel.isCollapsed||!e.clipboardData)return;
        const selection=sel.getRangeAt(0);if(!selection.intersectsNode(list))return;
        const out=[];let previous=-1;
        for(let i=0;i<list.children.length;i++){
            const line=list.children[i];if(!selection.intersectsNode(line))continue;
            const cut=document.createRange();cut.selectNodeContents(line);
            if(selection.compareBoundaryPoints(Range.START_TO_START,cut)>0)cut.setStart(selection.startContainer,selection.startOffset);
            if(selection.compareBoundaryPoints(Range.END_TO_END,cut)<0)cut.setEnd(selection.endContainer,selection.endOffset);
            if(previous!==-1)out.push(rows[previous].eol);
            out.push(cut.toString());previous=i;
        }
        e.clipboardData.setData("text/plain",out.join(""));e.preventDefault();
    });
    window.addEventListener("message",e=>{
        const m=e.data;
        if(m.type==="page"){
            if(m.page===0 && !m.target)widths.length=0;
            current=m.page;start=m.line;pages=m.pages;total=m.lines??null;rows=split(m.text,m.sep);draw(m.target);
        }else if(m.type==="indexed"){pages=m.pages;total=m.lines;updateStatus();}
        else if(m.type==="error")$("position").textContent=m.message;
    });
    api.postMessage({type:"ready"});
})();
