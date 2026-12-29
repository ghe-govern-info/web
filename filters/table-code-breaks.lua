-- Let long inline code wrap inside table cells, so the table keeps its column widths.
-- An identifier such as `strictPluginOnlyCustomization` has no break point: in PDF it ran out of its p{}
-- column into the next one; in HTML the browser widened its column and squeezed the others.
-- Each Code inline is split before inner capitals (camelCase) and after . / _ -, then
-- - LaTeX: the pieces are joined by \penalty50. A regular line break costs far less, so TeX breaks an
--   identifier only when it would otherwise overflow its column;
-- - HTML: a <wbr> marks each break point.
-- Only tables with explicit column widths are changed; HTML tables that Quarto leaves to the browser's
-- auto layout (tbl-colwidths: auto, e.g. tables containing links) keep their unbreakable code.
-- Runs at post-render, after Quarto has resolved the widths; in PDF it must precede table-row-rules.lua,
-- which turns each table into raw LaTeX.

local is_latex, is_html = quarto.doc.is_format("latex"), quarto.doc.is_format("html")
if not (is_latex or is_html) then
  return {}
end

local function split_identifier(text)
  local parts, start = {}, 1
  -- Byte-wise ASCII checks, so multi-byte UTF-8 sequences are never split.
  for i = 2, #text do
    local prev, cur = text:sub(i - 1, i - 1), text:sub(i, i)
    if (prev:match("%l") and cur:match("%u"))
      or (prev:match("[%./_%-]") and not cur:match("[%./_%-]") and text:sub(1, i - 1):find("%w")) then
      parts[#parts + 1] = text:sub(start, i - 1)
      start = i
    end
  end
  parts[#parts + 1] = text:sub(start)
  return parts
end

local function escape_html(s)
  return (s:gsub('[&<>"]', { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }))
end

local function breakable(code)
  local parts = split_identifier(code.text)
  if #parts == 1 then
    return nil
  end
  if is_html then
    -- Raw HTML keeps a single <code> element; skip code with attributes rather than drop them.
    if code.identifier ~= "" or #code.classes > 0 or #code.attributes > 0 then
      return nil
    end
    for i, part in ipairs(parts) do
      parts[i] = escape_html(part)
    end
    return pandoc.RawInline("html", "<code>" .. table.concat(parts, "<wbr>") .. "</code>")
  end
  local inlines = pandoc.Inlines({})
  local rest_attr = pandoc.Attr("", code.classes, code.attributes)
  for i, part in ipairs(parts) do
    if i > 1 then
      inlines:insert(pandoc.RawInline("latex", "\\penalty50\\relax"))
    end
    inlines:insert(pandoc.Code(part, i == 1 and code.attr or rest_attr))
  end
  return inlines
end

local function has_column_widths(tbl)
  for _, colspec in ipairs(tbl.colspecs) do
    local width = colspec[2]
    if type(width) == "number" and width > 0 then
      return true
    end
  end
  return false
end

function Table(tbl)
  if has_column_widths(tbl) then
    return tbl:walk({ Code = breakable })
  end
end
