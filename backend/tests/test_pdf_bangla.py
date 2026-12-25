import pytest

from scripts.pdf_bangla_test import PDF_BASE_DIR, build_test_html, render_test_pdf_bytes


def _import_weasyprint_or_skip():
    try:
        import weasyprint
    except (ImportError, OSError) as exc:
        pytest.skip(f"WeasyPrint/Pango unavailable: {exc}")
    return weasyprint


def test_bangla_pdf_assets_and_html_content() -> None:
    """Verify bundled fonts and required Bangla/English test content exist."""
    fonts_dir = PDF_BASE_DIR / "fonts"
    expected_fonts = [
        "NotoSansBengali-Regular.ttf",
        "NotoSansBengali-Bold.ttf",
        "NotoSans-Regular.ttf",
        "NotoSans-Bold.ttf",
    ]
    for font_name in expected_fonts:
        font_path = fonts_dir / font_name
        assert font_path.is_file(), f"Missing font file: {font_path}"
        assert font_path.stat().st_size > 0, f"Empty font file: {font_path}"

    html = build_test_html()
    assert "@font-face" in html
    assert "size: A4" in html
    assert "<table" in html
    assert "8:05 AM" in html
    assert "০১২৩৪৫৬৭৮৯" in html
    assert "0123456789" in html
    for conjunct in ("ক্ষ", "স্ত্রী", "জ্ঞান", "দ্ব", "ন্ত", "শ্রী", "বিদ্যালয়"):
        assert conjunct in html


def test_bangla_pdf_renders_with_embedded_fonts() -> None:
    """Render test HTML to PDF and verify PDF header and embedded fonts."""
    _import_weasyprint_or_skip()

    pdf_bytes = render_test_pdf_bytes()
    assert pdf_bytes.startswith(b"%PDF")
    assert b"/FontFile2" in pdf_bytes or b"/FontFile3" in pdf_bytes
    assert b"NotoSansBengali" in pdf_bytes
    assert b"NotoSans" in pdf_bytes
