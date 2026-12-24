import asyncio
import html
import logging
from pathlib import Path
import time
from typing import Any

from app.core.errors import PdfBusyError, PdfFailedError, ShebaBondhuError

logger = logging.getLogger(__name__)

PDF_ASSETS_DIR = Path(__file__).resolve().parent.parent.parent / "pdf"
TEMPLATE_PATH = Path(__file__).resolve().parent / "templates" / "doctor_summary.html"
DEFAULT_RENDER_TIMEOUT_SECONDS = 20.0


def _esc(val: Any) -> str:
    return html.escape(str(val if val is not None else ""), quote=True)


def _render_medicines_block(summary: dict[str, Any]) -> str:
    labels = summary["labels"]
    no_data = summary["no_data_text"]
    medicines = summary.get("medicines") or []
    if not medicines:
        return f'<p class="empty-text">{_esc(no_data)}</p>'

    rows_html = []
    for med in medicines:
        rows_html.append(
            "<tr>"
            f"<td>{_esc(med.get('name'))}</td>"
            f"<td>{_esc(med.get('dose'))}</td>"
            f"<td>{_esc(med.get('times_display'))}</td>"
            f"<td>{_esc(med.get('instructions'))}</td>"
            "</tr>"
        )
    return (
        '<table class="data-table">'
        "<thead><tr>"
        f"<th>{_esc(labels['med_name'])}</th>"
        f"<th>{_esc(labels['med_dose'])}</th>"
        f"<th>{_esc(labels['med_times'])}</th>"
        f"<th>{_esc(labels['med_instructions'])}</th>"
        "</tr></thead>"
        f"<tbody>{''.join(rows_html)}</tbody>"
        "</table>"
    )


def _render_sugar_block(summary: dict[str, Any]) -> str:
    labels = summary["labels"]
    no_data = summary["no_data_text"]
    sugar = (summary.get("readings") or {}).get("sugar") or {}
    rows = sugar.get("rows") or []
    stats = sugar.get("stats")
    if not rows or not stats:
        return f'<p class="empty-text">{_esc(no_data)}</p>'

    stats_html = (
        '<div class="stats-bar">'
        f"<strong>{_esc(labels['count'])}:</strong> {_esc(stats['count'])} &bull; "
        f"<strong>{_esc(labels['min'])}:</strong> {_esc(stats['min_display'])} &bull; "
        f"<strong>{_esc(labels['max'])}:</strong> {_esc(stats['max_display'])} &bull; "
        f"<strong>{_esc(labels['average'])}:</strong> {_esc(stats['average_display'])} &bull; "
        f"<strong>{_esc(labels['trend'])}:</strong> {_esc(stats['direction_display'])}"
        "</div>"
    )
    rows_html = []
    for row in rows:
        rows_html.append(
            "<tr>"
            f"<td>{_esc(row.get('date_time'))}</td>"
            f"<td>{_esc(row.get('value'))}</td>"
            f"<td>{_esc(row.get('context'))}</td>"
            "</tr>"
        )
    return (
        stats_html
        + '<table class="data-table">'
        "<thead><tr>"
        f"<th>{_esc(labels['date_time'])}</th>"
        f"<th>{_esc(labels['value'])}</th>"
        f"<th>{_esc(labels['context'])}</th>"
        "</tr></thead>"
        f"<tbody>{''.join(rows_html)}</tbody>"
        "</table>"
    )


def _render_bp_block(summary: dict[str, Any]) -> str:
    labels = summary["labels"]
    no_data = summary["no_data_text"]
    bp = (summary.get("readings") or {}).get("bp") or {}
    rows = bp.get("rows") or []
    stats = bp.get("stats")
    if not rows or not stats:
        return f'<p class="empty-text">{_esc(no_data)}</p>'

    stats_html = (
        '<div class="stats-bar">'
        f"<strong>{_esc(labels['count'])}:</strong> {_esc(stats['count'])} &bull; "
        f"<strong>{_esc(labels['min'])}:</strong> {_esc(stats['min_display'])} &bull; "
        f"<strong>{_esc(labels['max'])}:</strong> {_esc(stats['max_display'])} &bull; "
        f"<strong>{_esc(labels['average'])}:</strong> {_esc(stats['average_display'])} &bull; "
        f"<strong>{_esc(labels['trend'])}:</strong> {_esc(stats['direction_display'])}"
        "</div>"
    )
    rows_html = []
    for row in rows:
        rows_html.append(
            "<tr>"
            f"<td>{_esc(row.get('date_time'))}</td>"
            f"<td>{_esc(row.get('value'))}</td>"
            "</tr>"
        )
    return (
        stats_html
        + '<table class="data-table">'
        "<thead><tr>"
        f"<th>{_esc(labels['date_time'])}</th>"
        f"<th>{_esc(labels['value'])}</th>"
        "</tr></thead>"
        f"<tbody>{''.join(rows_html)}</tbody>"
        "</table>"
    )


def _render_adherence_block(summary: dict[str, Any]) -> str:
    labels = summary["labels"]
    no_data = summary["no_data_text"]
    adh = summary.get("adherence") or {}
    if not adh.get("has_data"):
        return f'<p class="empty-text">{_esc(no_data)}</p>'

    return (
        '<table class="adherence-grid"><tr>'
        f"<td><span class=\"metric-value\">{_esc(adh.get('percent_display'))}</span>"
        f"<span class=\"metric-label\">{_esc(labels['adherence_pct'])}</span></td>"
        f"<td><span class=\"metric-value\">{_esc(adh.get('taken', 0))}</span>"
        f"<span class=\"metric-label\">{_esc(labels['taken'])}</span></td>"
        f"<td><span class=\"metric-value\">{_esc(adh.get('missed', 0))}</span>"
        f"<span class=\"metric-label\">{_esc(labels['missed'])}</span></td>"
        f"<td><span class=\"metric-value\">{_esc(adh.get('late', 0))}</span>"
        f"<span class=\"metric-label\">{_esc(labels['late'])}</span></td>"
        "</tr></table>"
    )


def _render_alerts_block(summary: dict[str, Any]) -> str:
    labels = summary["labels"]
    no_data = summary["no_data_text"]
    alerts = summary.get("alerts") or []
    if not alerts:
        return f'<p class="empty-text">{_esc(no_data)}</p>'

    rows_html = []
    for alert in alerts:
        sev = alert.get("severity")
        badge_cls = "badge-red" if sev == "red" else "badge-yellow"
        rows_html.append(
            "<tr>"
            f"<td>{_esc(alert.get('date_display'))}</td>"
            f'<td><span class="{badge_cls}">{_esc(alert.get("severity_label"))}</span></td>'
            f"<td>{_esc(alert.get('reason_label'))}</td>"
            "</tr>"
        )
    return (
        '<table class="data-table">'
        "<thead><tr>"
        f"<th>{_esc(labels['date_time'])}</th>"
        f"<th>{_esc(labels['severity'])}</th>"
        f"<th>{_esc(labels['reason'])}</th>"
        "</tr></thead>"
        f"<tbody>{''.join(rows_html)}</tbody>"
        "</table>"
    )


def _render_note_block(summary: dict[str, Any]) -> str:
    note = summary.get("note")
    if not note:
        return f'<p class="empty-text">{_esc(summary["no_data_text"])}</p>'
    return f'<div class="note-box">{_esc(note)}</div>'


class PdfRenderer:
    """
    Renders doctor summary HTML (stdlib escaping, no Jinja2) and converts it
    to in-memory PDF bytes via WeasyPrint in a thread pool behind an
    asyncio.Semaphore(1) with a 20-second timeout.
    """

    def __init__(
        self,
        *,
        template_path: Path = TEMPLATE_PATH,
        assets_dir: Path = PDF_ASSETS_DIR,
        timeout_seconds: float = DEFAULT_RENDER_TIMEOUT_SECONDS,
        acquire_timeout_seconds: float | None = None,
    ) -> None:
        self.template_path = template_path
        self.assets_dir = assets_dir
        self.timeout_seconds = timeout_seconds
        self.acquire_timeout_seconds = (
            timeout_seconds if acquire_timeout_seconds is None else acquire_timeout_seconds
        )
        self._semaphore = asyncio.Semaphore(1)
        self._template_cache: str | None = None

    def _load_template(self) -> str:
        if self._template_cache is None:
            self._template_cache = self.template_path.read_text(encoding="utf-8")
        return self._template_cache

    def render_html(self, summary: dict[str, Any]) -> str:
        """Render the HTML document using stdlib escaping only (no WeasyPrint required)."""
        labels = summary["labels"]
        no_data = summary["no_data_text"]
        patient = summary["patient"]
        allergies = summary.get("allergies") or []
        conditions = summary.get("conditions") or []

        replacements: dict[str, str] = {
            "{{LANG}}": _esc(summary["language"]),
            "{{TITLE}}": _esc(labels["title"]),
            "{{SUBTITLE}}": _esc(labels["subtitle"]),
            "{{PERIOD_DISPLAY}}": _esc(summary["period_display"]),
            "{{GENERATED_LABEL}}": _esc(labels["generated_at"]),
            "{{GENERATED_AT}}": _esc(summary["generated_at_display"]),
            "{{PATIENT_SECTION}}": _esc(labels["patient_section"]),
            "{{NAME_LABEL}}": _esc(labels["name"]),
            "{{AGE_LABEL}}": _esc(labels["age"]),
            "{{GENDER_LABEL}}": _esc(labels["gender"]),
            "{{BLOOD_LABEL}}": _esc(labels["blood_group"]),
            "{{HEIGHT_LABEL}}": _esc(labels["height"]),
            "{{WEIGHT_LABEL}}": _esc(labels["weight"]),
            "{{PATIENT_NAME}}": _esc(patient["name"]),
            "{{PATIENT_AGE}}": _esc(patient["age_display"]),
            "{{PATIENT_GENDER}}": _esc(patient["gender_display"]),
            "{{PATIENT_BLOOD}}": _esc(patient["blood_group"]),
            "{{PATIENT_HEIGHT}}": _esc(patient["height_display"]),
            "{{PATIENT_WEIGHT}}": _esc(patient["weight_display"]),
            "{{ALLERGIES_LABEL}}": _esc(labels["allergies"]),
            "{{ALLERGIES_BODY}}": _esc(", ".join(allergies)) if allergies else _esc(no_data),
            "{{CONDITIONS_LABEL}}": _esc(labels["conditions"]),
            "{{CONDITIONS_BODY}}": _esc(", ".join(conditions)) if conditions else _esc(no_data),
            "{{MEDICINES_SECTION}}": _esc(labels["medicines_section"]),
            "{{MEDICINES_BODY}}": _render_medicines_block(summary),
            "{{READINGS_SECTION}}": _esc(labels["readings_section"]),
            "{{SUGAR_TITLE}}": _esc(labels["sugar_title"]),
            "{{SUGAR_BODY}}": _render_sugar_block(summary),
            "{{BP_TITLE}}": _esc(labels["bp_title"]),
            "{{BP_BODY}}": _render_bp_block(summary),
            "{{ADHERENCE_SECTION}}": _esc(labels["adherence_section"]),
            "{{ADHERENCE_BODY}}": _render_adherence_block(summary),
            "{{ALERTS_SECTION}}": _esc(labels["alerts_section"]),
            "{{ALERTS_BODY}}": _render_alerts_block(summary),
            "{{NOTE_SECTION}}": _esc(labels["note_section"]),
            "{{NOTE_BODY}}": _render_note_block(summary),
            "{{FOOTER_TEXT}}": _esc(summary["footer"]),
        }

        html_out = self._load_template()
        for placeholder, value in replacements.items():
            html_out = html_out.replace(placeholder, value)
        return html_out

    def _render_weasyprint_sync(self, html_str: str) -> bytes:
        """Lazy WeasyPrint import; writes ONLY to in-memory bytes (never disk/storage)."""
        import weasyprint

        return weasyprint.HTML(
            string=html_str,
            base_url=str(self.assets_dir),
        ).write_pdf()

    async def render_pdf(self, summary: dict[str, Any]) -> bytes:
        """Render summary dict into in-memory PDF bytes with concurrency=1 and timeout."""
        html_str = self.render_html(summary)
        start = time.monotonic()

        try:
            await asyncio.wait_for(
                self._semaphore.acquire(),
                timeout=self.acquire_timeout_seconds,
            )
        except TimeoutError as exc:
            logger.warning("PDF renderer busy: semaphore acquire timed out")
            raise PdfBusyError() from exc

        try:
            elapsed = time.monotonic() - start
            remaining = max(0.01, self.timeout_seconds - elapsed)
            pdf_bytes = await asyncio.wait_for(
                asyncio.to_thread(self._render_weasyprint_sync, html_str),
                timeout=remaining,
            )
            if not isinstance(pdf_bytes, (bytes, bytearray)):
                raise PdfFailedError()
            return bytes(pdf_bytes)
        except TimeoutError as exc:
            logger.warning("PDF render timed out after %.2fs", time.monotonic() - start)
            raise PdfBusyError(
                message="PDF rendering timed out. Please try again shortly."
            ) from exc
        except ShebaBondhuError:
            raise
        except (ImportError, OSError, Exception) as exc:
            # Never log HTML, PDF bytes, or health data.
            logger.warning("PDF rendering failed: error_type=%s", type(exc).__name__)
            raise PdfFailedError() from exc
        finally:
            self._semaphore.release()


_pdf_renderer: PdfRenderer | None = None


def get_pdf_renderer() -> PdfRenderer:
    """Dependency provider for PdfRenderer."""
    global _pdf_renderer
    if _pdf_renderer is None:
        _pdf_renderer = PdfRenderer()
    return _pdf_renderer


def set_pdf_renderer(renderer: PdfRenderer | None) -> None:
    """Override PdfRenderer (e.g. for testing)."""
    global _pdf_renderer
    _pdf_renderer = renderer
