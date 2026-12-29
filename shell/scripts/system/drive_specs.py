"""Speed of a drive: what the maker rates it for (sequential, MB/s) and what its connection allows.

The rating isn't readable from the drive, so known models are listed here; any other shows only its connection.
"""
import re

# (model, minimum size in GB, read, write): the first row that matches wins, bigger sizes first
RATED = [
    (r"MP600 PRO XT", 1900, 7100, 6800),
    (r"MP600 PRO XT", 900, 7100, 5800),
    (r"SN770(?!M)", 1900, 5150, 4850),
    (r"SN770(?!M)", 900, 5150, 4900),
    (r"Samsung SSD 980 (?!PRO)", 900, 3500, 3000),
]
# PCIe usable MB/s per lane, by link speed in GT/s
LANE = {"2.5": (1, 250), "5.0": (2, 500), "8.0": (3, 985), "16.0": (4, 1969), "32.0": (5, 3938)}


def read(path):
    try:
        with open(path) as f:
            return f.read().strip()
    except OSError:
        return ""


def link(dev):
    """("PCIe 4.0 x4", 7876) for an NVMe drive, ("", 0) if unknown. The maximum: at rest the link may slow down."""
    base = f"/sys/block/{dev}/device/device"
    speed, width = read(f"{base}/max_link_speed").split(" ")[0], read(f"{base}/max_link_width")
    if speed not in LANE or not width.isdigit():
        return "", 0
    gen, lane = LANE[speed]
    return f"PCIe {gen}.0 x{width}", lane * int(width)


def specs(dev, model, size):
    """{ link, linkMax, read, write } in MB/s; read and write are 0 for a model that isn't listed"""
    name, top = link(dev)
    rated = next(((r, w) for pattern, gb, r, w in RATED if size >= gb * 1e9 and re.search(pattern, model, re.I)), (0, 0))
    return {"link": name, "linkMax": top, "read": rated[0], "write": rated[1]}
