-- PDF/LaTeX only: draw a horizontal rule between the body rows of every table.
-- Pandoc's LaTeX writer only emits \toprule, the header \midrule and \bottomrule, and has no
-- option for row rules, so each table is written with Pandoc's own LaTeX writer and a
-- \midrule is inserted after every body row except the last (which keeps the \bottomrule).

if not quarto.doc.is_format("latex") then
  return {}
end

local function add_row_rules(latex)
  local head, body, tail = latex:match("^(.-\\endlastfoot\n)(.*\n)(\\end{longtable}.*)$")
  if not body then
    return nil
  end

  local lines, row_ends, depth = {}, {}, 0
  for line in body:gmatch("[^\n]*\n") do
    lines[#lines + 1] = line
    local _, opened = line:gsub("\\begin{minipage}", "")
    local _, closed = line:gsub("\\end{minipage}", "")
    depth = depth + opened - closed
    -- A row ends with " \\"; a line break inside a cell is also "\\" but sits inside a minipage.
    if depth == 0 and line:match(" \\\\\n$") then
      row_ends[#row_ends + 1] = #lines
    end
  end
  if #row_ends < 2 then
    return nil
  end

  for i = 1, #row_ends - 1 do
    lines[row_ends[i]] = lines[row_ends[i]] .. "\\midrule\\noalign{}\n"
  end
  return head .. table.concat(lines) .. tail
end

function Pandoc(doc)
  local converted = false
  doc.blocks = doc.blocks:walk({
    Table = function(tbl)
      local latex = add_row_rules(pandoc.write(pandoc.Pandoc({ tbl }), "latex"))
      if latex then
        converted = true
        return pandoc.RawBlock("latex", latex)
      end
    end,
  })
  if converted then
    -- The template loads longtable/booktabs only when the document has Table nodes;
    -- the tables are now raw LaTeX, so keep that preamble enabled.
    doc.meta.tables = true
  end
  return doc
end
