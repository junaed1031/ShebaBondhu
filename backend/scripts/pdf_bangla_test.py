#!/usr/bin/env python3
"""
Render a one-page A4 proof-of-concept PDF with mixed Bangla and English text
to scripts/test_bangla.pdf using WeasyPrint and locally bundled Noto fonts.
"""

from pathlib import Path
import sys

PDF_BASE_DIR = Path(__file__).resolve().parent.parent / "app" / "pdf"
OUTPUT_FILE = Path(__file__).resolve().parent / "test_bangla.pdf"


def build_test_html() -> str:
    """Return a self-contained one-page A4 HTML document for Bangla PDF verification."""
    return """<!DOCTYPE html>
<html lang="bn">
<head>
  <meta charset="utf-8">
  <title>ShebaBondhu Bangla PDF Test</title>
  <style>
    @font-face {
      font-family: "Noto Sans Bengali";
      src: url("fonts/NotoSansBengali-Regular.ttf") format("truetype");
      font-weight: 400;
      font-style: normal;
    }

    @font-face {
      font-family: "Noto Sans Bengali";
      src: url("fonts/NotoSansBengali-Bold.ttf") format("truetype");
      font-weight: 700;
      font-style: normal;
    }

    @font-face {
      font-family: "Noto Sans";
      src: url("fonts/NotoSans-Regular.ttf") format("truetype");
      font-weight: 400;
      font-style: normal;
    }

    @font-face {
      font-family: "Noto Sans";
      src: url("fonts/NotoSans-Bold.ttf") format("truetype");
      font-weight: 700;
      font-style: normal;
    }

    @page {
      size: A4;
      margin: 16mm;
    }

    * {
      box-sizing: border-box;
    }

    body {
      font-family: "Noto Sans Bengali", "Noto Sans", sans-serif;
      font-size: 11pt;
      line-height: 1.55;
      color: #1f2933;
      margin: 0;
    }

    header {
      border-bottom: 2px solid #006a60;
      padding-bottom: 8px;
      margin-bottom: 16px;
    }

    h1 {
      font-weight: 700;
      font-size: 19pt;
      color: #006a60;
      margin: 0 0 4px 0;
    }

    h2 {
      font-weight: 700;
      font-size: 12.5pt;
      color: #102a43;
      margin: 16px 0 8px 0;
    }

    .subtitle {
      font-size: 10pt;
      color: #52606d;
      margin: 0;
    }

    p {
      margin: 0 0 10px 0;
    }

    .card {
      background: #f5f9f8;
      border: 1px solid #cce3df;
      border-radius: 6px;
      padding: 10px 14px;
      margin: 12px 0;
    }

    .conjunct-list {
      font-size: 12.5pt;
      margin: 4px 0 0 0;
    }

    .digits-grid {
      width: 100%;
      border-collapse: collapse;
      margin-top: 6px;
    }

    .digits-grid th,
    .digits-grid td {
      border: 1px solid #cbd2d9;
      padding: 7px 10px;
      text-align: left;
      vertical-align: top;
    }

    .digits-grid th {
      background: #006a60;
      color: #ffffff;
      font-weight: 700;
    }

    .digits-grid tr:nth-child(even) td {
      background: #f8fafc;
    }

    .highlight {
      font-weight: 700;
      color: #004d46;
    }

    footer {
      margin-top: 22px;
      padding-top: 8px;
      border-top: 1px solid #d9e2ec;
      font-size: 9pt;
      color: #627d98;
    }
  </style>
</head>
<body>
  <header>
    <h1>সেবাবন্ধু — Bangla &amp; English PDF পরীক্ষা</h1>
    <p class="subtitle">WeasyPrint Rendering Proof &bull; One-Page A4 Layout &bull; Time: <span class="highlight">8:05 AM</span></p>
  </header>

  <section>
    <h2>১. মিশ্র বাংলা ও ইংরেজি অনুচ্ছেদ (Mixed Bangla &amp; English Text)</h2>
    <p>
      এটি একটি এক পৃষ্ঠার A4 PDF পরীক্ষার নথি। ShebaBondhu প্ল্যাটফর্মে রোগীর স্বাস্থ্য তথ্য
      স্পষ্টভাবে বাংলা (Noto Sans Bengali) ও ইংরেজি (Noto Sans) ফন্টে রেন্ডার হচ্ছে কি না তা যাচাই
      করাই এই পরীক্ষার উদ্দেশ্য। সকালের ওষুধ খাওয়ার সময়: <strong>8:05 AM</strong> (সকাল ৮:০৫)।
    </p>
    <p>
      Regular text weight (400) এবং <strong>Bold text weight (700)</strong> উভয়ই এই নথিতে পরীক্ষা
      করা হয়েছে—যেমন: <strong>Metformin 500mg</strong> প্রতিদিন খাবারের পর গ্রহণ করুন।
    </p>
  </section>

  <section class="card">
    <h2>২. যুক্তাক্ষর পরীক্ষা (Conjunct Letters Test)</h2>
    <p class="conjunct-list">
      ক্ষ &nbsp;|&nbsp; স্ত্রী &nbsp;|&nbsp; জ্ঞান &nbsp;|&nbsp; দ্ব &nbsp;|&nbsp; ন্ত &nbsp;|&nbsp; শ্রী &nbsp;|&nbsp; বিদ্যালয়
    </p>
    <p>
      উদাহরণ বাক্য: পরীক্ষা (ক্ষ), স্ত্রী (স্ত্রী), বিজ্ঞান ও জ্ঞান (জ্ঞান), দ্বন্দ্ব (দ্ব), শান্ত ও আন্তরিক (ন্ত),
      শ্রীমতী ও শ্রী (শ্রী), বিদ্যালয় (বিদ্যালয়)।
    </p>
  </section>

  <section>
    <h2>৩. বাংলা ও ইংরেজি সংখ্যা এবং সময় (Digits &amp; Time)</h2>
    <p>
      বাংলা সংখ্যা (Bangla digits): <strong>০১২৩৪৫৬৭৮৯</strong><br>
      ইংরেজি সংখ্যা (English digits): <strong>0123456789</strong><br>
      নির্ধারিত সময় (12-hour time): <strong>8:05 AM</strong>
    </p>
  </section>

  <section>
    <h2>৪. নমুনা সারণি (Sample Table)</h2>
    <table class="digits-grid">
      <thead>
        <tr>
          <th>বিষয় (Item)</th>
          <th>বাংলা বিবরণ (Bangla)</th>
          <th>ইংরেজি / মান (English / Value)</th>
          <th>সময় (Time)</th>
        </tr>
      </thead>
      <tbody>
        <tr>
          <td>১ / 1</td>
          <td>সকালের ওষুধ (পরীক্ষামূলক)</td>
          <td>Sample Tablet 500mg</td>
          <td>8:05 AM</td>
        </tr>
        <tr>
          <td>২ / 2</td>
          <td>রক্তে শর্করা (উপবাস)</td>
          <td>7.2 mmol/L (১৩০ mg/dL)</td>
          <td>7:30 AM</td>
        </tr>
        <tr>
          <td>৩ / 3</td>
          <td>রক্তচাপ পরিমাপ</td>
          <td>120/80 mmHg (১২০/৮০)</td>
          <td>9:15 PM</td>
        </tr>
        <tr>
          <td>৪ / 4</td>
          <td>যুক্তাক্ষর যাচাই</td>
          <td>ক্ষ, স্ত্রী, জ্ঞান, দ্ব, ন্ত, শ্রী, বিদ্যালয়</td>
          <td>8:05 AM</td>
        </tr>
      </tbody>
    </table>
  </section>

  <footer>
    ShebaBondhu Backend &bull; Proof-of-concept PDF test only (not a real medical summary). &bull; 8:05 AM &bull; ০১২৩৪৫৬৭৮৯ / 0123456789
  </footer>
</body>
</html>
"""


def render_test_pdf_bytes() -> bytes:
    """Render the Bangla PDF test HTML to PDF bytes using WeasyPrint."""
    import weasyprint

    return weasyprint.HTML(
        string=build_test_html(),
        base_url=str(PDF_BASE_DIR),
    ).write_pdf()


def main() -> int:
    try:
        pdf_bytes = render_test_pdf_bytes()
    except (ImportError, OSError) as exc:
        print(
            f"WeasyPrint or its system libraries (Pango/HarfBuzz) could not be loaded: {exc}\n"
            "See backend/README.md ('Bangla PDF Rendering Test (WeasyPrint)') for Windows "
            "(MSYS2 + WEASYPRINT_DLL_DIRECTORIES) and Docker setup instructions.",
            file=sys.stderr,
        )
        return 1

    OUTPUT_FILE.write_bytes(pdf_bytes)
    print(f"Generated {OUTPUT_FILE} ({len(pdf_bytes)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
