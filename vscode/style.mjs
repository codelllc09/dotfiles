// Fedora VS Code 1.148.0，原文件和备份均须通过 SHA-256 校验。
import { createHash, randomUUID } from 'node:crypto'
import { chmodSync, constants, copyFileSync, existsSync, lstatSync, readFileSync, renameSync, unlinkSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'

const app = '/usr/share/code/resources/app'
const markdown = 'extensions/markdown-language-features/markdown-editor-out/'
const read = path => readFileSync(path, 'utf8')
const asset = name => read(new URL(name, import.meta.url))
const hash = text => createHash('sha256').update(text).digest('hex')

function workbench(css) {
    const selector = /\.monaco-workbench\.linux(?::lang\((?:zh-Hans|zh-Hant|ja|ko)\))?\{font-family:(?=system-ui,)/g
    if (css.match(selector)?.length !== 5) throw Error('Linux 字体规则不匹配')
    return css.replace(selector, '$&"Maple Mono NF CN",')
}

function editor(js) {
    // 复制本版删除线的分词器和解析方法，保留原来的 ~ 和 ~~ 语义。
    const tokenizer = js.slice(js.indexOf('function bd(t){'), js.indexOf('var y6={tokenize:'))
    const parse = js.slice(js.indexOf('_parseStrikethrough(){'), js.indexOf('_parseAutolink(){'))
    if (!tokenizer.includes('singleTilde') || !parse.includes('strikethroughSequence'))
        throw Error('Markdown 解析器不匹配')
    const highlight = tokenizer.replace('function bd(', 'function yogaHighlight(')
        .replaceAll('strikethrough', 'highlight').replaceAll('126', '61')
    const parseHighlight = parse.replaceAll('Strikethrough', 'Highlight').replaceAll('strikethrough', 'highlight')
    const changes = [
        ['vd(),bd(),wd()', 'vd(),bd(),yogaHighlight({singleTilde:false}),wd()'],
        ['}kind="strikethrough";get children()', ';this.kind=e.content==="=="?"highlight":"strikethrough"}get children()'],
        ['case"strikethrough":e.push', 'case"highlight":e.push(this._parseHighlight());return;case"strikethrough":e.push'],
        ['r.tokenType==="codeTextData")&&e.push', 'r.tokenType==="codeTextData"||(r.tokenType==="characterEscapeValue"&&this._source.slice(r.startOffset,r.endOffset)==="="))&&e.push'],
        [parse, parse + parseHighlight],
        ['case"strikethrough":return new $r', 'case"highlight":return new $r(t,"mark","md-obsidian-highlight",e,ji(r));case"strikethrough":return new $r'],
        ['}kind="strikethrough"},N0=', ',this.kind=e.kind}},N0='],
        ['case"strikethrough":return Te', 'case"highlight":case"strikethrough":return Te'],
        ['case"strikethrough":return!0', 'case"highlight":case"strikethrough":return!0'],
        ['this.#h=c,this.#a=this._register', 'this.#h=c,attachMarkdownSourceLineNumbers(c,i,be,oe),this.#a=this._register'],
    ]
    for (const [before, after] of changes) {
        if (js.indexOf(before) < 0 || js.indexOf(before) !== js.lastIndexOf(before))
            throw Error('Markdown 锚点不唯一 ' + before.slice(0, 40))
        js = js.replace(before, () => after)
    }
    return js + '\n' + highlight + '\n' + asset('line-numbers.js')
}

const files = [
    ['out/vs/workbench/workbench.desktop.main.css', '525367da85742498047673047eba0f5b969e7c0dca493cc9d3415af79f0ca9b8', workbench],
    [markdown + 'editor.css', '7417462f31642c1d92f58a6d7324417cdf9006104fc85c98419e7d2627ce3802', css => css + '\n' + asset('markdown.css')],
    [markdown + 'editor.js', '916d784a10c6805da484a5f6e1b83d419fccb5ad949777243d701d6db6f5eb3c', editor],
]

function inspect(root, [name, sha, transform]) {
    const path = join(root, name)
    const backup = path + '.yoga-original'
    const stat = lstatSync(path)
    if (!stat.isFile() || (existsSync(backup) && !lstatSync(backup).isFile()))
        throw Error(name + ' 文件类型异常')
    const current = read(path)
    const original = existsSync(backup) ? read(backup) : current
    if (hash(original) !== sha) throw Error(name + ' 原文件或备份不匹配，请核对 VS Code 版本')
    const patched = transform(original)
    if (current !== original && current !== patched) throw Error(name + ' 已被其他程序修改，停止覆盖')
    console.log(name.split('/').pop(), current === original ? '原版' : '已应用')
    return { path, backup, current, original, patched, mode: stat.mode & 0o777 }
}

function replace(file, text) {
    const tmp = file.path + '.' + randomUUID()
    try {
        writeFileSync(tmp, text, { flag: 'wx', mode: file.mode })
        chmodSync(tmp, file.mode)
        if (read(tmp) !== text) throw Error('写入校验失败 ' + file.path)
        renameSync(tmp, file.path)
    } finally {
        if (existsSync(tmp)) unlinkSync(tmp)
    }
}

export function run(action, root = app) {
    if (!['check', 'apply', 'restore'].includes(action)) throw Error('用法 style.mjs [check|apply|restore]')
    const plan = files.map(file => inspect(root, file))
    if (action === 'check') return
    const changed = []
    const backups = []
    try {
        for (const file of plan) {
            const target = action === 'apply' ? file.patched : file.original
            if (file.current === target) continue
            if (read(file.path) !== file.current) throw Error('文件已变化 ' + file.path)
            if (!existsSync(file.backup)) {
                copyFileSync(file.path, file.backup, constants.COPYFILE_EXCL)
                backups.push(file.backup)
                if (read(file.backup) !== file.original) throw Error('备份校验失败 ' + file.path)
            }
            replace(file, target)
            changed.push(file)
        }
    } catch (error) {
        for (const file of changed.reverse()) replace(file, file.current)
        for (const backup of backups) unlinkSync(backup)
        throw error
    }
    if (action === 'restore')
        for (const file of plan) if (existsSync(file.backup)) unlinkSync(file.backup)
    console.log(action === 'apply' ? '已应用' : '已还原', changed.length, '个文件发生变化')
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
    try { run(process.argv[2] ?? 'check') }
    catch (error) { console.error(error.message); process.exitCode = 1 }
}
