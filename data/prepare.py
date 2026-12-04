"""Build the SP/FTSE fixtures for GPROD2 and MATVEC2 from the original workbook.

Source: O. Akbilgic (2013), Istanbul Stock Exchange, UCI Machine Learning
Repository, https://doi.org/10.24432/C54P4J (CC BY 4.0).

Keep consecutive trading observations in workbook order. A missing date or
return is an error. Multiply returns by 1000, round ties to even, then clip
to [-127, 127]. Unclipped returns lose at most 0.0005 in return units.
"""

import csv
from datetime import date, timedelta
from decimal import Decimal, ROUND_HALF_EVEN
from pathlib import Path
from xml.etree import ElementTree
from zipfile import ZipFile

DATA = Path(__file__).resolve().parent
TAG = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"


def observations():
    with ZipFile(DATA / "data_akbilgic.xlsx") as workbook:
        strings = ElementTree.fromstring(workbook.read("xl/sharedStrings.xml"))
        labels = ["".join(entry.itertext()) for entry in strings]
        sheet = ElementTree.fromstring(workbook.read("xl/worksheets/sheet1.xml"))
    rows = sheet.find(TAG + "sheetData").findall(TAG + "row")
    # The first row labels the ISE currencies. The second names the columns.
    headers = {labels[int(cell.findtext(TAG + "v"))]: cell.get("r")[:-1]
               for cell in rows[1] if cell.get("t") == "s"}
    previous = None
    for row in rows[2:]:
        values = {cell.get("r"): cell.findtext(TAG + "v") for cell in row}
        serial, sp, ftse = [values.get(headers[name] + row.get("r"))
                            for name in ("date", "SP", "FTSE")]
        if None in (serial, sp, ftse):
            raise ValueError(f"Missing date, SP, or FTSE on workbook row {row.get('r')}")
        day = date(1899, 12, 30) + timedelta(days=int(serial))
        if previous is not None and day <= previous:
            raise ValueError(f"Dates out of order on {day}")
        previous = day
        yield day, Decimal(sp), Decimal(ftse)


def quantize(value):
    rounded = (1000 * value).to_integral_value(rounding=ROUND_HALF_EVEN)
    return max(-127, min(127, int(rounded)))


def pack_bytes(*values):
    return sum((value & 0xff) << (8 * index) for index, value in enumerate(values))


def main():
    days = [(day, sp, ftse, quantize(sp), quantize(ftse)) for day, sp, ftse in observations()]
    with (DATA / "uci_istanbul_sp_ftse.csv").open("w", newline="") as output:
        writer = csv.writer(output, lineterminator="\n")
        writer.writerow(("date", "sp_return", "ftse_return", "sp_q", "ftse_q"))
        writer.writerows(days)

    with (DATA / "uci_ga_matvec_inputs.csv").open("w", newline="") as output:
        writer = csv.writer(output, lineterminator="\n")
        writer.writerow(("date_a", "date_b", "a1", "a2", "b1", "b2", "ga_rs1", "ga_rs2",
                         "mat_rs1", "mat_rs2", "expected_dot", "expected_wedge", "expected_packed"))
        for previous, current in zip(days, days[1:]):
            a1, a2 = previous[3:]
            b1, b2 = current[3:]
            dot = a1 * b1 + a2 * b2
            wedge = a1 * b2 - a2 * b1
            packed = ((wedge & 0xffff) << 16) | (dot & 0xffff)
            vector_b = f"0x{pack_bytes(b1, b2):08X}"
            writer.writerow((previous[0], current[0], a1, a2, b1, b2,
                             f"0x{pack_bytes(a1, a2):08X}", vector_b,
                             f"0x{pack_bytes(a1, a2, -a2, a1):08X}", vector_b,
                             dot, wedge, f"0x{packed:08X}"))
    print(f"Prepared {len(days)} trading days and {len(days) - 1} consecutive pairs.")


if __name__ == "__main__":
    main()
