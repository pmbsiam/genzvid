const escapeHtml = value => String(value ?? "").replace(/[&<>"']/g, character => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
})[character]);

function safeHttpsUrl(value) {
  try {
    const parsed = new URL(value);
    return parsed.protocol === "https:" ? parsed.href : "";
  } catch {
    return "";
  }
}

function inlineMarkup(value, linkFor) {
  const pattern = /(\*\*[^*\n]+\*\*|~~[^~\n]+~~|\x60[^\x60\n]+\x60|\*[^*\n]+\*|https?:\/\/[^\s<>]+|(^|[^A-Za-z0-9._%+-])@[A-Za-z0-9_-]{3,40}(?![A-Za-z0-9_-]))/g;
  let output = "";
  let offset = 0;
  for (const match of value.matchAll(pattern)) {
    output += escapeHtml(value.slice(offset, match.index));
    const token = match[0];
    if (token.startsWith("**")) output += "<strong>" + escapeHtml(token.slice(2, -2)) + "</strong>";
    else if (token.startsWith("~~")) output += "<del>" + escapeHtml(token.slice(2, -2)) + "</del>";
    else if (token.startsWith("`")) output += "<code>" + escapeHtml(token.slice(1, -1)) + "</code>";
    else if (token.startsWith("*")) output += "<em>" + escapeHtml(token.slice(1, -1)) + "</em>";
    else if (!token.startsWith("http") && token.includes("@")) {
      const mention = token.slice(token.lastIndexOf("@"));
      const prefix = token.slice(0, token.lastIndexOf("@"));
      output += escapeHtml(prefix) + "<a class=\"post-mention\" href=\"/@" + encodeURIComponent(mention.slice(1)) + "\">" + escapeHtml(mention) + "</a>";
    } else {
      const href = linkFor(token);
      output += href
        ? '<a href="' + escapeHtml(href) + '" target="_blank" rel="noopener noreferrer">' + escapeHtml(token) + "</a>"
        : escapeHtml(token);
    }
    offset = match.index + token.length;
  }
  return output + escapeHtml(value.slice(offset));
}

export function formatPostText(value, linkFor = safeHttpsUrl) {
  const text = String(value ?? "").slice(0, 20000);
  if (!text.trim()) return "";
  const lines = text.split("\n").slice(0, 300);
  if (text.startsWith("[Table]\n")) {
    const rows = text.slice(8).split("\n").slice(0, 30).map(line => line.split("\t").slice(0, 10));
    return '<div class="post-table-scroll"><table>' + rows.map((row, index) =>
      "<tr>" + row.map(cell => {
        const tag = index === 0 ? "th" : "td";
        return "<" + tag + ">" + inlineMarkup(cell, linkFor) + "</" + tag + ">";
      }).join("") + "</tr>"
    ).join("") + "</table></div>";
  }
  if (lines.length && lines.every(line => /^[-*] /.test(line))) {
    return "<ul>" + lines.map(line => "<li>" + inlineMarkup(line.slice(2), linkFor) + "</li>").join("") + "</ul>";
  }
  if (lines.length && lines.every(line => /^\d+\. /.test(line))) {
    return "<ol>" + lines.map(line => "<li>" + inlineMarkup(line.replace(/^\d+\. /, ""), linkFor) + "</li>").join("") + "</ol>";
  }
  return "<p>" + lines.map(line => inlineMarkup(line, linkFor)).join("<br>") + "</p>";
}
