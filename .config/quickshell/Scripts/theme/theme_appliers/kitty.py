import os
import subprocess

from color_utils import sanitize_color, terminal_ansi_palette


def apply(home, colors):
    bg = sanitize_color(colors["bg"])
    fg = sanitize_color(colors["fg"])
    accent = sanitize_color(colors["accent"])
    muted = sanitize_color(colors["muted"])
    border = sanitize_color(colors["border"])
    bgSecondary = sanitize_color(colors["bgSecondary"])

    ansi = terminal_ansi_palette(colors)
    ansi_lines = "\n".join(f"color{i:<2} {c}" for i, c in ansi.items())

    kitty_theme = f"""foreground              {fg}
background              {bg}
selection_foreground    {bg}
selection_background    {accent}
cursor                  {fg}
cursor_text_color       {bg}
url_color               {accent}
active_border_color     {accent}
inactive_border_color   {border}
bell_border_color       {accent}
active_tab_foreground   {bg}
active_tab_background   {accent}
inactive_tab_foreground {muted}
inactive_tab_background {bgSecondary}
tab_bar_background      {bg}
{ansi_lines}
"""
    kitty_dir = os.path.join(home, ".config", "kitty")
    os.makedirs(kitty_dir, exist_ok=True)
    with open(os.path.join(kitty_dir, "theme.conf"), "w") as f2:
        f2.write(kitty_theme)
    subprocess.run("kill -SIGUSR1 $(pidof kitty) 2>/dev/null", shell=True)
