function attachMarkdownSourceLineNumbers(view, model, derived, autorun) {
    const gutter = document.createElement("div");
    gutter.className = "md-source-line-numbers";
    gutter.setAttribute("aria-hidden", "true");
    view.element.classList.add("md-with-source-line-numbers");
    view.overlayContainer.appendChild(gutter);

    const lineStarts = derived(view, reader => {
        const text = model.sourceText.read(reader).value;
        const starts = [0];
        for (let i = text.indexOf("\n"); i !== -1; i = text.indexOf("\n", i + 1)) {
            starts.push(i + 1);
        }
        return starts;
    });

    function lineNumberAt(starts, offset) {
        let low = 0;
        let high = starts.length;
        while (low < high) {
            const middle = Math.floor((low + high) / 2);
            if (starts[middle] <= offset) low = middle + 1;
            else high = middle;
        }
        return low;
    }

    const labels = new Map();
    view._register(autorun(reader => {
        const starts = lineStarts.read(reader);
        const layout = view.measuredLayout.visualLineMap.read(reader);
        const width = (2 * String(starts.length).length + 1) + "ch";
        if (view.element.style.getPropertyValue("--md-source-gutter-width") !== width) {
            view.element.style.setProperty("--md-source-gutter-width", width);
        }

        const visible = new Set();
        let lastNumber = 0;
        for (const line of layout.sourceLines) {
            if (!line.runs.length || line.rect.height <= 0) continue;
            let from = Infinity;
            let to = 0;
            for (const run of line.runs) {
                from = Math.min(from, run.sourceStart);
                to = Math.max(to, run.sourceStart, run.sourceEndExclusive - 1);
            }
            const last = lineNumberAt(starts, to);
            if (last <= lastNumber) continue;
            const first = Math.max(lastNumber + 1, lineNumberAt(starts, from));
            lastNumber = last;

            let label = labels.get(first);
            if (!label) {
                label = document.createElement("span");
                labels.set(first, label);
                gutter.appendChild(label);
            }
            visible.add(first);
            const number = first === last ? String(first) : first + "\u2013" + last;
            const top = (line.rect.top + line.rect.height / 2) + "px";
            if (label.dataset.number !== number) label.dataset.number = number;
            if (label.style.top !== top) label.style.top = top;
        }
        for (const [number, label] of labels) {
            if (visible.has(number)) continue;
            label.remove();
            labels.delete(number);
        }
    }));
    view._register({ dispose() {
        gutter.remove();
        view.element.classList.remove("md-with-source-line-numbers");
        view.element.style.removeProperty("--md-source-gutter-width");
    } });
}
