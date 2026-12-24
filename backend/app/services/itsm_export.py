"""Выгрузка ITSM (4me) приводится к тем же полям, что лист «Заявки» СТП.

В таблице два листа: закрытые и открытые заявки. Колонки английские и без
ленты комментариев, поэтому тип, блок, категорию, SLA и ожидание клиента
собираем из Service Instance, Team, Resolution Target и Updated At.
"""

import re
from datetime import datetime

from app.services.analytics_processor import (
    COL_BLOCK,
    COL_CATEGORY,
    COL_CLOSED,
    COL_CREATED,
    COL_CUSTOM_FIELDS,
    COL_MEMBER,
    COL_NUMBER,
    COL_OIV,
    COL_ORGANIZATION,
    COL_REQUESTED_BY,
    COL_SOLVED,
    COL_STATUS,
    COL_STATUS_4ME,
    COL_SUBJECT,
    COL_TICKET_ID,
    COL_TYPE,
    COL_USER_CONFIRMED,
    build_dataset,
    cell_to_text,
    parse_datetime,
)

_ITSM_MARKERS = {"id", "status", "created at"}
_INN_RE = re.compile(r"\s*ИНН\s+\d+", re.IGNORECASE)
_ACCOUNT_SUFFIX_RE = re.compile(r"\s*@\S+")

_STATUS_LABELS = {
    "completed": "Завершено",
    "waiting_for_customer": "Ожидание действий от клиента",
    "in_progress": "В работе",
    "assigned": "Назначено",
}

_CATEGORY_LABELS = {
    "incident": "Инцидент",
    "rfi": "Запрос информации",
    "rfc": "Запрос на изменение",
    "other": "Прочее",
}

_STP_HEADERS = [
    COL_NUMBER,
    COL_TICKET_ID,
    COL_CREATED,
    COL_CLOSED,
    COL_SUBJECT,
    COL_TYPE,
    COL_BLOCK,
    COL_CATEGORY,
    COL_STATUS_4ME,
    COL_STATUS,
    COL_SOLVED,
    COL_USER_CONFIRMED,
    COL_MEMBER[0],
    COL_REQUESTED_BY,
    COL_OIV,
    COL_ORGANIZATION,
    COL_CUSTOM_FIELDS,
]


def sheet_is_itsm_export(values: list[list[object]]) -> bool:
    for row in values[:8]:
        labels = {
            text.lower()
            for cell in row
            if (text := cell_to_text(cell))
        }
        if _ITSM_MARKERS <= labels:
            return True
    return False


_IMPACT_LABELS = {
    "low": "Низкое",
    "medium": "Среднее",
    "high": "Высокое",
    "top": "Критическое",
}

_COMPLETION_LABELS = {
    "solved": "Решено",
    "no_reply": "Нет ответа",
    "withdrawn": "Отозвано",
    "unsolvable": "Нерешаемо",
    "duplicate": "Дубликат",
    "gone": "Не актуально",
    "rejected": "Отклонено",
    "workaround": "Обходное решение",
    "declined": "Отклонено",
}

_SOURCE_LABELS = {
    "email": "Почта",
    "4me self service": "Self Service",
}

_DROP_FIELDS = {
    "Сторона ошибки",
    "Решено",
    "Подтверждение от пользователя получено",
    "Блок",
    "Категория",
}

ORG_MAP_SHEET = "org_map_dict"
MARKING_SHEET = "marking"
UNMAPPED_OIV = "Не сопоставлено"
UNMARKED_LABEL = "Не размечено"

_ENUM_COLUMNS = (
    ("Тип", True),
    ("Услуга", False),
    ("Класс заявки", False),
    ("Статус 4me", False),
    ("Статус", False),
    ("Состояние", True),
    ("Группа статуса", True),
    ("Команда", False),
    ("Источник", False),
    ("Влияние", False),
    ("Причина завершения", False),
    ("Оценка", False),
    ("Колонка доски", False),
    ("Отвественный исполнитель", False),
    ("Заявитель", False),
    ("ОИВ", False),
    ("Организация", False),
    ("Модуль", True),
    ("Блок системы", False),
    ("Категория проблемы", False),
)

_DATE_COLUMNS = (
    "Дата создания",
    "Дата закрытия",
    "Дата обновления",
    "Целевой срок (SLA)",
)

_TEXT_COLUMNS = ("ID заявки", "Тема")


def build_itsm_dataset(
    tables: list[list[list[object]]],
    org_map: dict[str, str] | None = None,
    marking_map: dict[str, dict[str, str]] | None = None,
) -> dict:
    records = _merged_records(tables)
    rows = [_stp_row(index, record) for index, record in enumerate(records, start=1)]
    dataset = build_dataset([_STP_HEADERS, *rows])
    _attach_export_fields(dataset, records, org_map or {}, marking_map or {})
    dataset["profile"] = "itsm"
    return dataset


_ORG_MAP_ORG_HEADERS = {"organization", "организация"}
_ORG_MAP_OIV_HEADERS = {"oiv", "оив"}


_MARKING_ID_HEADERS = {"id"}
_MARKING_BLOCK_HEADERS = {"system_block", "блок системы", "блок"}
_MARKING_CATEGORY_HEADERS = {"category", "категория", "категория проблемы"}


def parse_marking(values: list[list[object]]) -> dict[str, dict[str, str]]:
    """Лист marking: ID, system_block, category. Ключ — ID заявки."""
    rows = [[cell_to_text(item) for item in row] for row in values]
    header_index = None
    id_col = None
    block_col = None
    category_col = None
    for index, row in enumerate(rows[:12]):
        labels = [(cell or "").strip().casefold() for cell in row]
        id_hits = [i for i, label in enumerate(labels) if label in _MARKING_ID_HEADERS]
        block_hits = [i for i, label in enumerate(labels) if label in _MARKING_BLOCK_HEADERS]
        category_hits = [
            i for i, label in enumerate(labels) if label in _MARKING_CATEGORY_HEADERS
        ]
        if id_hits and block_hits and category_hits:
            header_index = index
            id_col = id_hits[0]
            block_col = block_hits[0]
            category_col = category_hits[0]
            break
    if header_index is None or id_col is None or block_col is None or category_col is None:
        return {}

    mapping: dict[str, dict[str, str]] = {}
    for raw in rows[header_index + 1 :]:
        ticket_id = _ticket_id(raw[id_col] if id_col < len(raw) else None)
        if not ticket_id:
            continue
        block = (raw[block_col] if block_col < len(raw) else None) or ""
        category = (raw[category_col] if category_col < len(raw) else None) or ""
        mapping[ticket_id] = {
            "system_block": block.strip(),
            "category": category.strip(),
        }
    return mapping


def parse_org_map(values: list[list[object]]) -> dict[str, str]:
    """Лист org_map_dict: колонки Organization и oiv.

    «Организация» и «ОИВ» тоже принимаются. ИНН и хвост @аккаунт
    отбрасываются при сопоставлении с заявкой.
    """
    rows = [[cell_to_text(item) for item in row] for row in values]
    header_index = None
    org_col = None
    oiv_col = None
    for index, row in enumerate(rows[:12]):
        labels = [(cell or "").strip().casefold() for cell in row]
        org_hits = [i for i, label in enumerate(labels) if label in _ORG_MAP_ORG_HEADERS]
        oiv_hits = [i for i, label in enumerate(labels) if label in _ORG_MAP_OIV_HEADERS]
        if org_hits and oiv_hits:
            header_index = index
            org_col = org_hits[0]
            oiv_col = oiv_hits[0]
            break
    if header_index is None or org_col is None or oiv_col is None:
        return {}

    mapping: dict[str, str] = {}
    for raw in rows[header_index + 1 :]:
        organization = raw[org_col] if org_col < len(raw) else None
        oiv = raw[oiv_col] if oiv_col < len(raw) else None
        key = _org_key(organization)
        label = (oiv or "").strip()
        if key and label:
            mapping[key] = label
    return mapping


def _org_key(value: str | None) -> str:
    return _organization_name(value).casefold()


def _merged_records(
    tables: list[list[list[object]]],
) -> list[dict[str, str | None]]:
    merged: dict[str, dict[str, str | None]] = {}
    for values in tables:
        for record in _records_from_sheet(values):
            ticket_id = _ticket_id(record.get("ID"))
            if not ticket_id:
                continue
            current = merged.get(ticket_id)
            if current is None or _is_newer(record, current):
                merged[ticket_id] = record

    return sorted(merged.values(), key=_created_sort_key)


def _records_from_sheet(values: list[list[object]]) -> list[dict[str, str | None]]:
    rows = [[cell_to_text(item) for item in row] for row in values]
    header_index = _header_index(rows)
    if header_index is None:
        return []

    keys: list[str] = []
    seen: dict[str, int] = {}
    for index, label in enumerate(rows[header_index]):
        base = label or f"column_{index + 1}"
        count = seen.get(base, 0) + 1
        seen[base] = count
        keys.append(base if count == 1 else f"{base}_{count}")

    records = []
    for raw in rows[header_index + 1 :]:
        record = {
            key: raw[index] if index < len(raw) else None
            for index, key in enumerate(keys)
        }
        if _ticket_id(record.get("ID")):
            records.append(record)
    return records


def _header_index(rows: list[list[str | None]]) -> int | None:
    for index, row in enumerate(rows[:8]):
        labels = {cell.lower() for cell in row if cell}
        if _ITSM_MARKERS <= labels:
            return index
    return None


def _stp_row(number: int, record: dict[str, str | None]) -> list[str]:
    status = record.get("Status") or ""
    service = record.get("Service Instance")
    category = record.get("Category")
    team = record.get("Team")
    organization = _organization_name(record.get("Organization"))
    solved = _solved_label(status, record.get("Completion Reason"))
    confirmed = _confirmed_label(status, record.get("Satisfaction"))
    return [
        str(number),
        _ticket_id(record.get("ID")) or "",
        record.get("Created At") or "",
        record.get("Completed At") or "",
        record.get("Subject") or "",
        _ticket_type(service, category),
        _short_team(team) or "",
        _problem_category(service, category),
        status,
        _STATUS_LABELS.get(status, "В работе" if status else ""),
        solved,
        confirmed,
        _member_label(record.get("Member"), team),
        _short_account(record.get("Requested By")) or "",
        organization,
        organization,
        _custom_fields(record),
    ]


def _ticket_type(service: str | None, category: str | None) -> str:
    text = (service or "").lower()
    if any(hint in text for hint in ("ошиб", "сбой", "инцидент")):
        return "Ошибка"
    if "консультац" in text:
        return "Консультация"
    if any(hint in text for hint in ("доступ", "учетн", "учётн")):
        return "Доступ"
    if any(hint in text for hint in ("контент", "улучш", "доработ", "изменен")):
        return "Доработка"
    return {
        "incident": "Ошибка",
        "rfi": "Консультация",
        "rfc": "Доработка",
    }.get((category or "").lower(), "Прочее")


def _problem_category(service: str | None, category: str | None) -> str:
    short = _strip_prefix(service, "КРР МР. ")
    if short:
        return short
    return _CATEGORY_LABELS.get((category or "").lower(), category or "")


def _short_team(value: str | None) -> str:
    return _strip_prefix(value, "КРР МР. ")


def _strip_prefix(value: str | None, prefix: str) -> str:
    text = (value or "").strip()
    if text.startswith(prefix):
        text = text[len(prefix) :].strip()
    return text


def _member_label(member: str | None, team: str | None) -> str:
    del team
    return _short_account(member) or ""


def _short_account(value: str | None) -> str:
    text = (value or "").replace(" @moscow", "").strip()
    if "@" in text:
        text = text.split("@", 1)[0]
    return text.strip()


def _organization_name(value: str | None) -> str:
    text = _ACCOUNT_SUFFIX_RE.sub("", value or "")
    text = _INN_RE.sub("", text)
    return text.strip(" .")


def _solved_label(status: str, reason: str | None) -> str:
    if status != "completed":
        return ""
    return "Да" if (reason or "") == "solved" else "Нет"


def _confirmed_label(status: str, satisfaction: str | None) -> str:
    del status
    return "Да" if (satisfaction or "") == "satisfied" else ""


def _attach_export_fields(
    dataset: dict,
    records: list[dict[str, str | None]],
    org_map: dict[str, str],
    marking_map: dict[str, dict[str, str]],
) -> None:
    by_id = {}
    for record in records:
        ticket_id = _ticket_id(record.get("ID"))
        if ticket_id:
            by_id[ticket_id] = record

    for ticket in dataset["tickets"]:
        record = by_id.get(ticket["id"], {})
        source = _source_label(record.get("Source"))
        impact = _impact_label(record.get("Impact"))
        reason = _completion_label(record.get("Completion Reason"))
        satisfaction = "Доволен" if (record.get("Satisfaction") or "") == "satisfied" else ""
        agile = (record.get("Agile Board Column") or "").strip()
        itsm_category = _CATEGORY_LABELS.get(
            (record.get("Category") or "").lower(),
            (record.get("Category") or "").strip(),
        )
        team = _short_team(record.get("Team"))
        updated = parse_datetime(record.get("Updated At"))

        ticket["source"] = source or None
        ticket["impact"] = impact or None
        ticket["completion_reason"] = reason or None
        ticket["satisfaction"] = satisfaction or None
        ticket["agile_column"] = agile or None
        ticket["itsm_category"] = itsm_category or None
        ticket["reopen_count"] = _reopen_count(record.get("Reopen Count"))
        ticket["block"] = team or None
        ticket["error_side"] = None
        ticket["reaction_hours"] = None
        ticket["comment1_at"] = None
        ticket["work_taken_at"] = None
        ticket["waiting_started_at"] = None
        ticket["waiting_ended_at"] = None
        ticket["client_response_hours"] = None
        ticket["has_waiting_episode"] = False

        fields: dict[str, str] = ticket["fields"]
        service = fields.get("Категория") or ticket.get("problem_category") or ""
        for key in _DROP_FIELDS:
            fields.pop(key, None)
        fields["Услуга"] = service
        fields["Класс заявки"] = itsm_category
        fields["Команда"] = team
        fields["Источник"] = source
        fields["Влияние"] = impact
        fields["Причина завершения"] = reason
        fields["Оценка"] = satisfaction
        fields["Колонка доски"] = agile
        ticket["problem_category"] = service or None
        _apply_marking(ticket, marking_map.get(ticket["id"]))

        dates: dict[str, str] = ticket["dates"]
        dates.pop("Дата взятия в работу", None)
        if updated:
            dates["Дата обновления"] = updated.date().isoformat()

        _apply_org_map(ticket, org_map)

    dataset["columns"] = _itsm_columns(dataset["tickets"])


def _apply_marking(ticket: dict, marking: dict[str, str] | None) -> None:
    block = ((marking or {}).get("system_block") or "").strip() or UNMARKED_LABEL
    category = ((marking or {}).get("category") or "").strip() or UNMARKED_LABEL
    ticket["system_block"] = block
    ticket["marking_category"] = category
    fields: dict[str, str] = ticket["fields"]
    fields["Блок системы"] = block
    fields["Категория проблемы"] = category


def _apply_org_map(ticket: dict, org_map: dict[str, str]) -> None:
    organization = _organization_name(ticket.get("organization") or ticket.get("oiv"))
    mapped = org_map.get(_org_key(organization)) if organization else None
    oiv = mapped or UNMAPPED_OIV
    ticket["organization"] = organization or None
    ticket["oiv"] = oiv
    fields: dict[str, str] = ticket["fields"]
    if organization:
        fields["Организация"] = organization
    else:
        fields.pop("Организация", None)
    fields["ОИВ"] = oiv


def _itsm_columns(tickets: list[dict]) -> list[dict]:
    columns = []
    for key in _TEXT_COLUMNS:
        columns.append(
            {
                "key": key,
                "label": key,
                "kind": "text",
                "computed": False,
                "options": [],
            }
        )
    for key, computed in _ENUM_COLUMNS:
        values = [ticket["fields"].get(key) or "" for ticket in tickets]
        columns.append(
            {
                "key": key,
                "label": key,
                "kind": "enum",
                "computed": computed,
                "options": _options(values),
            }
        )
    for key in _DATE_COLUMNS:
        columns.append(
            {
                "key": key,
                "label": key,
                "kind": "date",
                "computed": key == "Целевой срок (SLA)",
                "options": [],
            }
        )
    return columns


def _options(values: list[str]) -> list[dict]:
    counts: dict[str, int] = {}
    empty = 0
    for value in values:
        if not value:
            empty += 1
            continue
        counts[value] = counts.get(value, 0) + 1
    options = [
        {"key": label, "label": label, "value": count}
        for label, count in sorted(counts.items(), key=lambda item: -item[1])
    ]
    if empty:
        options.append({"key": "", "label": "Пусто", "value": empty})
    return options


def _source_label(value: str | None) -> str:
    text = (value or "").strip()
    return _SOURCE_LABELS.get(text.lower(), text)


def _impact_label(value: str | None) -> str:
    text = (value or "").strip()
    return _IMPACT_LABELS.get(text.lower(), text)


def _completion_label(value: str | None) -> str:
    text = (value or "").strip()
    return _COMPLETION_LABELS.get(text.lower(), text)


def _reopen_count(value: str | None) -> int:
    text = (value or "").strip()
    if not text:
        return 0
    try:
        return int(float(text))
    except ValueError:
        return 0


def _custom_fields(record: dict[str, str | None]) -> str:
    lines = []
    resource = (record.get("#resource") or "").strip()
    target = (record.get("Resolution Target") or "").strip()
    service = (record.get("Service Instance") or "").strip()
    if resource:
        lines.append(f"resource: {resource}")
    if target:
        lines.append(f"close_time: {target}")
    if service:
        lines.append(f"service: {service}")
    return "\n".join(lines)


def _ticket_id(value: str | None) -> str | None:
    text = (value or "").strip()
    if text.endswith(".0") and text[:-2].isdigit():
        text = text[:-2]
    if text.isdigit() and len(text) >= 5:
        return text
    return None


def _is_newer(record: dict[str, str | None], current: dict[str, str | None]) -> bool:
    new_at = parse_datetime(record.get("Updated At"))
    old_at = parse_datetime(current.get("Updated At"))
    if new_at is None:
        return False
    if old_at is None:
        return True
    return new_at >= old_at


def _created_sort_key(record: dict[str, str | None]) -> datetime:
    return parse_datetime(record.get("Created At")) or datetime.min
