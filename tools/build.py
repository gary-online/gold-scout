"""Builds the installable addon in addon/GoldScout from src/.
Some source files are merged into one, so an update only ever needs /reload in game, never a restart."""
import pathlib, shutil
root = pathlib.Path(__file__).resolve().parent.parent
src, out = root / "src", root / "addon" / "GoldScout"
shutil.rmtree(out, ignore_errors=True)
out.mkdir(parents=True)
r = lambda n: (src / n).read_text(encoding="utf-8")
for n in ("Bindings.xml", "Market.lua", "Plan.lua"):
    shutil.copy(src / n, out / n)
merged_into_core = ("Earn.lua", "Tooltip.lua", "Shop.lua", "Today.lua", "Enchant.lua", "Savings.lua", "Mail.lua")
(out / "Core.lua").write_text(r("Core.lua") + "\n" + "".join("do\n" + r(n) + "end\n" for n in merged_into_core), encoding="utf-8")
(out / "UI.lua").write_text("do\n" + r("MarketTab.lua") + "end\n\ndo\n" + r("EnchantTab.lua") + "end\n\ndo\n" + r("SavingsTab.lua") + "end\n\n" + r("UI.lua"), encoding="utf-8")
toc = r("GoldScout.toc")
for n in merged_into_core + ("MarketTab.lua", "EnchantTab.lua", "SavingsTab.lua"):
    toc = toc.replace(n + "\n", "")
(out / "GoldScout.toc").write_text(toc, encoding="utf-8")
shutil.copytree(src / "Art", out / "Art")
print("built", out)
