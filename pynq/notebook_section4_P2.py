# P2 notebook section.
# Insert these md() and code() calls into make_notebook.py
# after P1's notebook generator is ready.

md("## 4. 後處理與畫框（P2）")

code("""
import display as V

count_hw, objs_hw = V.finish(
    res['stats'],
    res['pairs'],
    res['ovf']
)

count_sw, objs_sw, _ = G.run_all(rgb, INVERT)

V.show_hw_vs_sw(
    rgb,
    (count_hw, objs_hw),
    (count_sw, objs_sw),
    save='result_coins.png'
)
""")
