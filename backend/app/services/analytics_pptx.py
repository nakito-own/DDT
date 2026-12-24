"""Сборка обзорных слайдов дашборда СТП в .pptx."""

from io import BytesIO

from pptx import Presentation
from pptx.chart.data import CategoryChartData
from pptx.dml.color import RGBColor
from pptx.enum.chart import XL_CHART_TYPE
from pptx.enum.shapes import MSO_SHAPE
from pptx.enum.text import PP_ALIGN
from pptx.util import Emu, Inches, Pt

from app.schemas.analytics import AnalyticsKpi, AnalyticsPresentationRequest

_NAVY = RGBColor(0x1B, 0x3A, 0x4B)
_MUTED = RGBColor(0x5C, 0x6B, 0x73)
_BLUE = RGBColor(0x2F, 0x6F, 0xED)
_GREEN = RGBColor(0x2E, 0x9B, 0x6A)
_CARD = RGBColor(0xF4, 0xF7, 0xF8)
_WHITE = RGBColor(0xFF, 0xFF, 0xFF)
_PIE = (
    RGBColor(0x2F, 0x6F, 0xED),
    RGBColor(0x2E, 0x9B, 0x6A),
    RGBColor(0xD4, 0x94, 0x3A),
    RGBColor(0x7D, 0x6B, 0xC4),
    RGBColor(0xD6, 0x5C, 0x5C),
    RGBColor(0x4A, 0x90, 0xC2),
    RGBColor(0x6B, 0x7C, 0x93),
    RGBColor(0xC4, 0x7B, 0x4A),
)
_BAR_LIMIT = 12
_PIE_LIMIT = 8

_ITSM_BARS = (
    ("Категории проблемы", "marking_category"),
    ("Услуги", "problem_category"),
    ("Организации", "organization"),
    ("ОИВ", "oiv"),
    ("Исполнители", "executor"),
)
_ITSM_PIES = (
    (("Блоки системы", "system_block"), ("Категории проблемы", "marking_category")),
    (("Класс заявки", "itsm_category"), ("Статусы", "status_group")),
    (("Влияние", "impact"), ("Источник", "source")),
    (("Причина завершения", "completion_reason"), ("Тип услуги", "type")),
)
_STP_BARS = (
    ("Блоки системы", "block"),
    ("ОИВ", "oiv"),
    ("Категории проблем", "problem_category"),
)
_STP_PIES = (
    (("Тип обращений", "type"), ("Заявки по статусам", "status_group")),
    (("Сторона ошибки", "error_side"), ("Модули", "module")),
)


def build_analytics_pptx(body: AnalyticsPresentationRequest) -> bytes:
    presentation = Presentation()
    presentation.slide_width = Inches(13.333)
    presentation.slide_height = Inches(7.5)
    blank = presentation.slide_layouts[6]
    itsm = body.source == "stp_itsm"

    _title_slide(presentation, blank, body)
    _kpi_slide(presentation, blank, body.kpi, itsm=itsm)
    _trend_slide(presentation, blank, body)

    bars = _ITSM_BARS if itsm else _STP_BARS
    pies = _ITSM_PIES if itsm else _STP_PIES
    for title, key in bars:
        _bar_slide(presentation, blank, title, body.charts.get(key, []))
    for pair in pies:
        _pie_slide(presentation, blank, pair, body.charts)

    buffer = BytesIO()
    presentation.save(buffer)
    return buffer.getvalue()


def _title_slide(presentation: Presentation, layout, body: AnalyticsPresentationRequest) -> None:
    slide = presentation.slides.add_slide(layout)
    _band(slide)
    _text(
        slide,
        body.title,
        0.6,
        1.8,
        12,
        1.2,
        size=36,
        bold=True,
        color=_NAVY,
    )
    fetched = ""
    if body.fetched_at is not None:
        fetched = body.fetched_at.strftime("%d.%m.%Y %H:%M")
    lines = [
        body.period_label or "Весь период",
        f"{body.filtered_count} из {body.total_count} заявок"
        if body.filtered_count != body.total_count
        else f"{body.total_count} заявок",
    ]
    if body.sheet_name:
        lines.append(f"Лист: {body.sheet_name}")
    if fetched:
        lines.append(f"Данные на {fetched} UTC")
    if body.spreadsheet_id:
        lines.append(
            f"https://docs.google.com/spreadsheets/d/{body.spreadsheet_id}/edit"
        )
    _text(slide, "\n".join(lines), 0.6, 3.2, 11, 2.4, size=18, color=_MUTED)


def _kpi_slide(presentation: Presentation, layout, kpi: AnalyticsKpi, *, itsm: bool) -> None:
    slide = presentation.slides.add_slide(layout)
    _heading(slide, "Показатели")
    cards = _kpi_cards(kpi, itsm=itsm)
    columns = 4
    width = 2.9
    height = 1.7
    gap_x = 0.22
    gap_y = 0.28
    origin_x = 0.55
    origin_y = 1.5
    for index, (label, value, hint) in enumerate(cards):
        column = index % columns
        row = index // columns
        left = origin_x + column * (width + gap_x)
        top = origin_y + row * (height + gap_y)
        shape = slide.shapes.add_shape(
            MSO_SHAPE.ROUNDED_RECTANGLE,
            Inches(left),
            Inches(top),
            Inches(width),
            Inches(height),
        )
        shape.fill.solid()
        shape.fill.fore_color.rgb = _CARD
        shape.line.fill.background()
        frame = shape.text_frame
        frame.word_wrap = True
        frame.margin_left = Inches(0.16)
        frame.margin_right = Inches(0.12)
        frame.margin_top = Inches(0.18)
        frame.auto_size = None
        shape.text_frame.paragraphs[0].alignment = PP_ALIGN.LEFT
        _set_run(frame.paragraphs[0], value, size=26, bold=True, color=_NAVY)
        hint_paragraph = frame.add_paragraph()
        _set_run(hint_paragraph, label, size=13, bold=True, color=_BLUE)
        note = frame.add_paragraph()
        _set_run(note, hint, size=11, color=_MUTED)


def _trend_slide(presentation: Presentation, layout, body: AnalyticsPresentationRequest) -> None:
    trend = body.trend
    if trend is None or not trend.labels:
        return
    limit = 31
    labels = trend.labels[-limit:]
    created = trend.created[-limit:]
    closed = trend.closed[-limit:]
    if not any(created) and not any(closed):
        return
    slide = presentation.slides.add_slide(layout)
    _heading(slide, "Динамика: создание и закрытие")
    data = CategoryChartData()
    data.categories = _labels(labels, limit=limit)
    data.add_series("Создано", [int(value) for value in created])
    data.add_series("Закрыто", [int(value) for value in closed])
    chart = slide.shapes.add_chart(
        XL_CHART_TYPE.COLUMN_CLUSTERED,
        Inches(0.5),
        Inches(1.25),
        Inches(12.3),
        Inches(5.7),
        data,
    ).chart
    chart.has_legend = True
    _color_series(chart.series[0], _BLUE)
    if len(chart.series) > 1:
        _color_series(chart.series[1], _GREEN)


def _bar_slide(presentation: Presentation, layout, title: str, points: list) -> None:
    ranked = _ranked(points, _BAR_LIMIT)
    if not ranked:
        return
    slide = presentation.slides.add_slide(layout)
    note = ""
    if len(points) > len(ranked):
        note = f"Первые {len(ranked)} из {len(points)}"
    _heading(slide, title, note=note)
    data = CategoryChartData()
    data.categories = _labels([item.label for item in ranked])
    data.add_series("Заявки", [int(item.value) for item in ranked])
    chart = slide.shapes.add_chart(
        XL_CHART_TYPE.BAR_CLUSTERED,
        Inches(0.4),
        Inches(1.2),
        Inches(12.5),
        Inches(5.9),
        data,
    ).chart
    chart.has_legend = False
    _color_series(chart.series[0], _BLUE)


def _pie_slide(presentation: Presentation, layout, pair: tuple, charts: dict) -> None:
    ready = []
    for title, key in pair:
        ranked = _ranked(charts.get(key, []), _PIE_LIMIT)
        if ranked:
            ready.append((title, ranked, len(charts.get(key, []))))
    if not ready:
        return
    slide = presentation.slides.add_slide(layout)
    _heading(slide, " · ".join(title for title, _, _ in ready))
    width = 6.0 if len(ready) > 1 else 8.0
    for index, (title, ranked, total) in enumerate(ready):
        left = 0.4 + index * 6.4
        data = CategoryChartData()
        data.categories = _labels([item.label for item in ranked], limit=40)
        data.add_series(title, [int(item.value) for item in ranked])
        chart = slide.shapes.add_chart(
            XL_CHART_TYPE.DOUGHNUT,
            Inches(left),
            Inches(1.35),
            Inches(width),
            Inches(5.2),
            data,
        ).chart
        chart.has_legend = True
        _color_points(chart)
        if total > len(ranked):
            _text(
                slide,
                f"{title}: первые {len(ranked)} из {total}",
                left,
                6.7,
                width,
                0.35,
                size=11,
                color=_MUTED,
            )


def _kpi_cards(kpi: AnalyticsKpi, *, itsm: bool) -> list[tuple[str, str, str]]:
    total = kpi.total or 0

    def share(value: int) -> str:
        percent = 0 if total == 0 else round(value / total * 100)
        return f"{percent}% от всех"

    sla = "—" if not kpi.sla_known else f"{round(kpi.sla_ok / kpi.sla_known * 100)}%"
    cards = [
        ("Всего заявок", str(kpi.total), f"{kpi.open} откр. / {kpi.closed} закр."),
        ("SLA (в срок)", sla, f"{kpi.sla_ok} из {kpi.sla_known} с целевым сроком"),
        ("Время решения", _duration(kpi.median_resolution_hours), "медиана закрытых"),
    ]
    if itsm:
        cards.extend(
            [
                ("Сбои", str(kpi.errors), share(kpi.errors)),
                ("Просрочено", str(kpi.overdue_open), "открытые позже срока"),
                ("Ждут клиента", str(kpi.waiting_open), share(kpi.waiting_open)),
                ("Повторно открыты", str(kpi.reopened), share(kpi.reopened)),
                ("Довольны", str(kpi.satisfaction_known), share(kpi.satisfaction_known)),
            ]
        )
    else:
        waiting = kpi.top_waiting_oiv or "—"
        cards.extend(
            [
                ("Подтверждено", str(kpi.confirmed), share(kpi.confirmed)),
                ("Просрочено", str(kpi.overdue_open), "открытые заявки"),
                (
                    "Скорость реакции",
                    _duration(kpi.median_reaction_hours),
                    f"из {kpi.reaction_count} с двумя комментариями",
                ),
                ("Ошибки", str(kpi.errors), share(kpi.errors)),
                (
                    "Ожидание от ОИВ",
                    waiting,
                    _duration(kpi.top_waiting_oiv_hours),
                ),
            ]
        )
    return cards


def _ranked(points: list, limit: int) -> list:
    ordered = sorted(points, key=lambda item: item.value, reverse=True)
    return [item for item in ordered if item.value > 0][:limit]


def _labels(values: list[str], limit: int = 48) -> list[str]:
    seen: dict[str, int] = {}
    labels = []
    for raw in values:
        text = " ".join((raw or "—").split()) or "—"
        if len(text) > limit:
            text = text[: limit - 1].rstrip() + "…"
        count = seen.get(text, 0) + 1
        seen[text] = count
        labels.append(text if count == 1 else f"{text} ({count})")
    return labels


def _duration(hours: float | None) -> str:
    if hours is None:
        return "—"
    if hours < 24:
        return f"{round(hours)} ч"
    return f"{round(hours / 24)} д"


def _band(slide) -> None:
    shape = slide.shapes.add_shape(
        MSO_SHAPE.RECTANGLE, Emu(0), Emu(0), Inches(13.333), Inches(0.18)
    )
    shape.fill.solid()
    shape.fill.fore_color.rgb = _BLUE
    shape.line.fill.background()


def _heading(slide, title: str, note: str = "") -> None:
    _band(slide)
    _text(slide, title, 0.45, 0.35, 9.5, 0.55, size=26, bold=True, color=_NAVY)
    if note:
        _text(slide, note, 9.6, 0.42, 3.2, 0.4, size=12, color=_MUTED, align=PP_ALIGN.RIGHT)


def _text(
    slide,
    text: str,
    left: float,
    top: float,
    width: float,
    height: float,
    *,
    size: int,
    color: RGBColor,
    bold: bool = False,
    align=PP_ALIGN.LEFT,
) -> None:
    box = slide.shapes.add_textbox(
        Inches(left), Inches(top), Inches(width), Inches(height)
    )
    frame = box.text_frame
    frame.word_wrap = True
    frame.paragraphs[0].alignment = align
    lines = text.split("\n")
    _set_run(frame.paragraphs[0], lines[0], size=size, bold=bold, color=color)
    for line in lines[1:]:
        paragraph = frame.add_paragraph()
        paragraph.alignment = align
        _set_run(paragraph, line, size=size, bold=bold, color=color)


def _set_run(paragraph, text: str, *, size: int, color: RGBColor, bold: bool = False) -> None:
    paragraph.clear()
    run = paragraph.add_run()
    run.text = text
    run.font.size = Pt(size)
    run.font.bold = bold
    run.font.color.rgb = color
    run.font.name = "Calibri"


def _color_series(series, color: RGBColor) -> None:
    fill = series.format.fill
    fill.solid()
    fill.fore_color.rgb = color


def _color_points(chart) -> None:
    series = chart.series[0]
    for index, point in enumerate(series.points):
        fill = point.format.fill
        fill.solid()
        fill.fore_color.rgb = _PIE[index % len(_PIE)]
