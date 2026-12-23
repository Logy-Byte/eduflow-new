# School building asset

Original, offline, architectural-massing render made in Blender 4.3.2 using modeled concrete, warm masonry, slate frames, glazing, entrance canopy, columns, windows and roof details. No source images or generative reference content. This is a conceptual school building, not a real institution. Rendered Cycles CPU, with transparent background. The final 500×260 WebP has alpha and is ~21 KB; both light and dark surfaces use the same asset without synthetic UI gradients.

Rebuild from `frontend_flutter`:

```sh
blender -b -t 4 -P tool/illustrations/render_school.py -- /tmp/eduflow-school.png
python tool/illustrations/prepare_school.py /tmp/eduflow-school.png
```
