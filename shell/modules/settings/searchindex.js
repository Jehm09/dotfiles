.pragma library

// Índice del buscador de Settings sacado del código de cada página: cada SettingRow (label, description) con el
// título de la Section que lo contiene, y las Section sueltas. Así un ajuste nuevo se encuentra sin registrarlo.

// Propiedades propias de un bloque `Tipo { … }` (sin lo que está dentro de llaves, corchetes o paréntesis)
function ownText(text, open) {
    let depth = 0, own = "", quote = null;
    for (let i = open; i < text.length; i++) {
        const c = text[i];
        if (quote) {
            if (depth === 1) own += c;
            if (c === "\\") { if (depth === 1) own += text[i + 1]; i++; }
            else if (c === quote) quote = null;
            continue;
        }
        if (c === "/" && text[i + 1] === "/") { const e = text.indexOf("\n", i); i = e < 0 ? text.length : e - 1; continue; }
        if (c === '"' || c === "'" || c === "`") quote = c;
        if (c === "{" || c === "[" || c === "(") { depth++; if (depth === 1) continue; }
        else if (c === "}" || c === "]" || c === ")") { depth--; if (depth === 0) return { own, end: i }; }
        if (depth === 1) own += c;
    }
    return { own, end: text.length };
}

function prop(own, name) {
    const m = own.match(new RegExp("(?:^|[;\\s])" + name + ":\\s*\"((?:[^\"\\\\]|\\\\.)*)\""));
    return m ? m[1].replace(/\\(.)/g, "$1") : "";
}

// [{ label, description, section }]; las secciones van con label vacío. Un GroupTitle (título chico que agrupa
// secciones, p. ej. Startup) cuenta como sección para las filas que siguen y no están en una Section con título
function parse(text) {
    const sections = [], headings = [], rows = [];
    const re = /\b(SettingRow|Section|GroupTitle)\s*\{/g;
    let m;
    while ((m = re.exec(text))) {
        const open = m.index + m[0].length - 1;
        const b = ownText(text, open);
        if (m[1] === "Section") {
            const title = prop(b.own, "title");
            if (title) sections.push({ title, subtitle: prop(b.own, "subtitle"), start: open, end: b.end });
        } else if (m[1] === "GroupTitle") {
            const title = prop(b.own, "text");
            if (title) headings.push({ title, pos: open });
        } else {
            const label = prop(b.own, "label");
            if (label) rows.push({ label, description: prop(b.own, "description"), pos: open });
        }
    }
    const sectionOf = pos => sections.filter(s => s.start < pos && pos < s.end).pop()?.title
        ?? headings.filter(h => h.pos < pos).pop()?.title ?? "";
    return sections.map(s => ({ label: "", description: s.subtitle, section: s.title }))
        .concat(headings.map(h => ({ label: "", description: "", section: h.title })))
        .concat(rows.map(r => ({ label: r.label, description: r.description, section: sectionOf(r.pos) })));
}

// Distancia de edición con letras cambiadas de lugar (errores de tipeo: "spetrum", "brigthness")
function lev(a, b) {
    const d = Array.from({ length: a.length + 1 }, (_, i) => [i]);
    for (let j = 1; j <= b.length; j++) d[0][j] = j;
    for (let i = 1; i <= a.length; i++)
        for (let j = 1; j <= b.length; j++) {
            d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
            if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) d[i][j] = Math.min(d[i][j], d[i - 2][j - 2] + 1);
        }
    return d[a.length][b.length];
}

// "Wi-Fi" → "wifi", "Auto-hide" → "autohide" (y "hide" igual calza por estar contenida)
const words = s => s.toLowerCase().replace(/-/g, "").split(/[^a-z0-9+%°]+/).filter(w => w);

// Una palabra de la búsqueda calza con un texto si alguna palabra empieza con ella, la contiene (3+ letras) o
// difiere en una letra (4+ letras)
function hits(token, list) {
    return list.some(w => w.startsWith(token) || (token.length >= 3 && w.includes(token))
        || (token.length >= 4 && (lev(token, w) <= 1 || lev(token, w.slice(0, token.length)) <= 1)));
}

// Puntaje de una entrada { name, place, extra }: 0 si alguna palabra no aparece; pesa más el nombre
function score(query, entry) {
    const tokens = words(query);
    if (!tokens.length) return 0;
    const name = words(entry.name), place = words(entry.place), extra = words(entry.extra);
    let total = 0;
    for (const t of tokens) {
        if (hits(t, name)) total += 3;
        else if (hits(t, place)) total += 2;
        else if (hits(t, extra)) total += 1;
        else return 0;
    }
    return total + (name.join(" ").startsWith(tokens.join(" ")) ? 2 : 0);
}
