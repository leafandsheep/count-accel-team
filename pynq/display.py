"""P2: PS postprocessing and result visualization."""

import numpy as np
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle
import golden


def finish(stats, pairs, ovf=False):
    """Merge equivalent labels and filter small objects."""

    # Overflow means the hardware result is unreliable.
    if ovf:
        return -1, []

    # Use the shared golden postprocessing algorithm.
    return golden.postprocess(stats, pairs)


def draw_result(rgb, count, objects, title='', save=None, ax=None):
    """Draw bounding boxes and object numbers on the input image."""

    # Create a new figure if no axes are provided.
    if ax is None:
        fig, ax = plt.subplots(figsize=(5, 5))
    else:
        fig = ax.figure

    # Display the original 128x128 RGB image.
    ax.imshow(np.asarray(rgb), interpolation='nearest')
    ax.axis('off')

    # Print the detected object count.
    print(f'數量 = {count}')

    if count == -1:
        # Do not draw bounding boxes when overflow occurs.
        ax.set_title(
            f'{title} OVERFLOW: result untrustworthy'.strip()
        )

    else:
        ax.set_title(f'{title} count = {count}'.strip())

        # Draw one bounding box for each object.
        for i, obj in enumerate(objects, start=1):
            area, xmin, xmax, ymin, ymax = map(int, obj)

            rect = Rectangle(
                (xmin - 0.5, ymin - 0.5),
                xmax - xmin + 1,
                ymax - ymin + 1,
                fill=False,
                edgecolor='lime',
                linewidth=1.5
            )

            ax.add_patch(rect)

            # Display the object number.
            ax.text(
                xmin,
                ymin,
                str(i),
                color='lime',
                fontsize=6,
                verticalalignment='bottom'
            )

            # Print object area and bounding box.
            print(
                f'#{i} 面積 {area}  '
                f'x [{xmin}, {xmax}]  '
                f'y [{ymin}, {ymax}]'
            )

    # Save the figure if requested.
    if save is not None:
        fig.savefig(save, dpi=150, bbox_inches='tight')

    return fig


def show_hw_vs_sw(rgb, hw, sw, save=None):
    """Compare hardware and software detection results."""

    count_hw, objs_hw = hw
    count_sw, objs_sw = sw

    fig, axes = plt.subplots(1, 2, figsize=(10, 5))

    # Hardware result.
    draw_result(
        rgb, count_hw, objs_hw,
        title='hardware', ax=axes[0]
    )

    # Software result.
    draw_result(
        rgb, count_sw, objs_sw,
        title='software', ax=axes[1]
    )

    if count_hw == -1:
        axes[0].set_title('hardware: OVERFLOW')

    if count_sw == -1:
        axes[1].set_title('software: OVERFLOW')

    # Normalize NumPy integers before comparison.
    hw_objects = [
        [int(v) for v in obj] for obj in objs_hw
    ]

    sw_objects = [
        [int(v) for v in obj] for obj in objs_sw
    ]

    # Compare both the count and every object.
    match = (
        count_hw == count_sw
        and hw_objects == sw_objects
    )

    fig.suptitle(
        'match' if match else 'MISMATCH',
        color='green' if match else 'red',
        fontsize=14
    )

    fig.tight_layout(rect=(0, 0, 1, 0.94))

    if save is not None:
        fig.savefig(save, dpi=150, bbox_inches='tight')

    return fig
