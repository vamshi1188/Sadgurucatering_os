package com.sadgurucatering.sadguru_catering

import android.graphics.Color
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import android.text.StaticLayout
import android.text.TextPaint
import java.io.ByteArrayOutputStream

// Android shapes Telugu using the same system font fallback as other native text.
// Run on the platform channel's background queue and keep the document in memory.
internal fun statementPdf(rows: List<List<String>>): ByteArray {
    val title = rows.first().joinToString("  ·  ")
    val headings = rows[6]
    val text = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize = 10f
        color = Color.rgb(40, 30, 30)
    }
    val heading = TextPaint(text).apply {
        textSize = 13f
        color = Color.rgb(139, 30, 30)
        isFakeBoldText = true
    }
    val doc = PdfDocument()
    try {
        var number = 0
        var y = 0
        fun layout(value: String, paint: TextPaint): StaticLayout =
            StaticLayout.Builder.obtain(value, 0, value.length, paint, 523).build()
        fun nextPage(): PdfDocument.Page {
            val page = doc.startPage(PdfDocument.PageInfo.Builder(595, 842, ++number).create())
            page.canvas.translate(36f, 36f)
            val header = layout(title, heading)
            header.draw(page.canvas)
            page.canvas.drawText("$number", 510f, 775f, text)
            y = header.height + 16
            return page
        }
        var page = nextPage()
        try {
            rows.drop(1).forEachIndexed { index, row ->
                val line = when {
                    index < 5 -> row.joinToString("   ")
                    index == 5 -> return@forEachIndexed
                    else -> headings.zip(row).filter { it.second.isNotEmpty() }
                        .joinToString("   ·   ") { (name, value) -> "$name  $value" }
                }
                val block = layout(line, text)
                // Split even unusually long multi-line descriptions at line boundaries.
                var first = 0
                while (first < block.lineCount) {
                    if (y + block.getLineBottom(first) - block.getLineTop(first) > 756) {
                        doc.finishPage(page)
                        page = nextPage()
                    }
                    val top = block.getLineTop(first)
                    var last = first
                    while (last + 1 < block.lineCount &&
                        y + block.getLineBottom(last + 1) - top <= 756) last++
                    val height = block.getLineBottom(last) - top
                    page.canvas.save()
                    page.canvas.clipRect(0, y, 523, y + height)
                    page.canvas.translate(0f, (y - top).toFloat())
                    block.draw(page.canvas)
                    page.canvas.restore()
                    y += height + 8
                    first = last + 1
                }
            }
        } finally {
            doc.finishPage(page)
        }
        return ByteArrayOutputStream().use { out ->
            doc.writeTo(out)
            out.toByteArray()
        }
    } finally {
        doc.close()
    }
}
