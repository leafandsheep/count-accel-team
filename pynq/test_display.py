"""P2 acceptance tests. No FPGA board is required."""

import sys
from pathlib import Path

import matplotlib
matplotlib.use('Agg')

import matplotlib.pyplot as plt

# Locate the repository regardless of working directory.
ROOT = Path(__file__).resolve().parent.parent

sys.path.insert(0, str(ROOT / 'golden'))
sys.path.insert(0, str(ROOT / 'pynq'))

import golden as G
from gen_testdata import make_images
import display as V


EXPECTED = {
    'black': 0,
    'edge': 2,
    'ushape': 1,
    'dots': 0,
    'coins': 10,
    'coins_inv': 10
}


def normalize(objects):
    """Convert all object values to Python integers."""
    return [
        [int(v) for v in obj]
        for obj in objects
    ]


def check(condition, message):
    if not condition:
        raise AssertionError(message)


def simulate_hw(rgb, invert):
    """Simulate the six hardware processing stages."""

    px = G.pack_rgb(rgb)
    g = G.gray(px)
    gs = G.gauss(g)
    h, total = G.hist(gs)
    t = G.otsu(h, total)
    b = G.binarize(gs, t, invert)

    stats, pairs, labels, ovf = G.ccl(b)

    return stats, pairs, ovf


def test_image(name, rgb, invert, out_dir):

    # Simulated hardware output.
    stats, pairs, ovf = simulate_hw(rgb, invert)

    count_hw, objs_hw = V.finish(
        stats, pairs, ovf
    )

    # Full software reference.
    count_sw, objs_sw, times = G.run_all(
        rgb, invert
    )

    # Compare the object count.
    check(
        count_hw == count_sw,
        f'count mismatch: HW={count_hw}, SW={count_sw}'
    )

    # Compare every object's area and coordinates.
    check(
        normalize(objs_hw) == normalize(objs_sw),
        'objects mismatch'
    )

    # Check the known expected count.
    check(
        count_hw == EXPECTED[name],
        f'expected {EXPECTED[name]}, got {count_hw}'
    )

    # Generate and save the result image.
    fig = V.draw_result(
        rgb,
        count_hw,
        objs_hw,
        save=out_dir / f'result_{name}.png'
    )

    try:
        # Check the number of bounding boxes.
        check(
            len(fig.axes[0].patches) == count_hw,
            'bounding box count mismatch'
        )
    finally:
        plt.close(fig)

    # Generate the hardware/software comparison image.
    if name == 'coins':
        fig = V.show_hw_vs_sw(
            rgb,
            (count_hw, objs_hw),
            (count_sw, objs_sw),
            save=out_dir / 'result_coins_hw_vs_sw.png'
        )

        try:
            check(
                len(fig.axes[0].patches) == count_hw,
                'hardware comparison box mismatch'
            )
            check(
                len(fig.axes[1].patches) == count_sw,
                'software comparison box mismatch'
            )
        finally:
            plt.close(fig)


def test_overflow(rgb):

    stats = [[100, 0, 9, 0, 9]]
    pairs = []

    # Overflow must discard otherwise valid objects.
    result = V.finish(stats, pairs, ovf=True)

    check(
        result == (-1, []),
        f'wrong overflow result: {result}'
    )

    # Ensure postprocess is not called during overflow.
    original = G.postprocess

    def forbidden(*args, **kwargs):
        raise AssertionError(
            'postprocess called during overflow'
        )

    G.postprocess = forbidden

    try:
        check(
            V.finish(stats, pairs, ovf=True) == (-1, []),
            'wrong overflow result'
        )
    finally:
        G.postprocess = original

    # Drawing an overflow result must not raise an error.
    fig = V.draw_result(rgb, -1, [])

    try:
        check(
            len(fig.axes[0].patches) == 0,
            'overflow must not draw boxes'
        )
        check(
            'OVERFLOW' in fig.axes[0].get_title(),
            'missing overflow title'
        )
    finally:
        plt.close(fig)


def main():

    out_dir = ROOT / 'out'
    out_dir.mkdir(parents=True, exist_ok=True)

    images = make_images()

    # Inverted coins image.
    images['coins_inv'] = 255 - images['coins']

    passed = 0
    failed = 0

    for name in EXPECTED:

        invert = 1 if name == 'coins_inv' else 0

        try:
            test_image(
                name, images[name], invert, out_dir
            )
            print(f'PASS test_display {name}')
            passed += 1

        except Exception as exc:
            print(f'FAIL test_display {name}: {exc}')
            failed += 1

    try:
        test_overflow(images['coins'])
        print('PASS test_display overflow')
        passed += 1

    except Exception as exc:
        print(f'FAIL test_display overflow: {exc}')
        failed += 1

    print(f'==== PASS {passed} / FAIL {failed} ====')

    if failed:
        sys.exit(1)


if __name__ == '__main__':
    main()
