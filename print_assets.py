"""Typography shared by the folder cover, boards and excerpt renderer."""

import os
from functools import lru_cache
from pathlib import Path

from PIL import ImageFont


@lru_cache(maxsize=128)
def font(name, size):
    return ImageFont.truetype(
        str(Path(os.environ["WINDIR"]) / "Fonts" / (name + ".ttf")), size
    )
