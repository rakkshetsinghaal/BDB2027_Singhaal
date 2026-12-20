# Submission Guide — NFL Big Data Bowl 2027

Deadline: **Wednesday, January 6, 2027, 11:59 PM UTC** (5:59 PM Chicago time). Target: submit by January 4.

## What Gets Submitted

The Kaggle competition takes one **Writeup** per entry. The Writeup must contain:

1. Readable markdown text: no more than 2,000 words, fewer than 10 tables and figures. `Document/Writeup.md` has 1,993 words counted from "## 1." to the end (captions, Table 1 and the reference list included; markdown syntax such as image paths and table pipes excluded), 8 figures and 1 table.
2. Embedded visuals: the PNGs in `Output/Figures/`, uploaded to the Writeup.
3. An attached **public Kaggle notebook**: `Output/Notebook/Kaggle_Notebook.ipynb` (Python: Kaggle no longer runs R).
4. A track: **Open Track**.

`Document/Writeup.pdf` is the formatted version of the same text (12 pt, 1.5 spacing, 0 pt before and after), built by `bash Bash/02_Run_All.sh writeup` from `Code/16_Writeup_Pdf.qmd`. Keep it for the record or for sponsor requests; the Writeup itself is entered as markdown on Kaggle. After any edit to `Writeup.md`, re-run the `writeup` step so the PDF matches.

## Steps

### 1. Make The Code Public (GitHub)

- Push the final commit to `github.com/rakkshetsinghaal/BDB2027_Singhaal`, then set the repository to **Public**. The notebook reads the committed results in `Output/` from it.
- Add a licence. The rules require winners to release the code under an OSI-approved licence that allows commercial use (Section 2.5), so MIT is the simple choice: on GitHub, use "Add file → Create new file → LICENSE → Choose a license template → MIT".
- Before making the repo public, check that nothing in it holds competition rows. `Raw_Data/`, `Clean_Data/` and `Log/` are git-ignored. `Output/` holds derived results only (figures, figure data twins, model summaries, bootstrap draws, predictions).

### 2. Create The Public Kaggle Notebook

1. On kaggle.com: Code → New Notebook → File → Import Notebook → upload `Output/Notebook/Kaggle_Notebook.ipynb`.
2. Settings: Internet **On** (the notebook reads the committed results from the public GitHub repo). New Kaggle
   notebooks are Python only, which this notebook is.
3. Add Data → Competitions → **NFL Big Data Bowl 2027**.
4. Save Version → **Save & Run All (Commit)**. Expected run time: a few minutes on Kaggle CPU (it reads the 84 MB Combine tracking file and small result tables).
5. After the run succeeds, set Sharing to **Public**.

### 3. Create The Writeup

1. Open the competition page, then Writeups (or "Submit") → New Writeup.
2. Title: *Beyond The Current Level: Combine Tracking, Growth And Role In The NFL*. Subtitle: *NFL Big Data Bowl 2027 · Open Track*.
3. Paste the text of `Document/Writeup.md`, from "## 1. Motivation" to the end.
4. Upload the 8 figures from `Output/Figures/`. Each image line in the markdown points to a local file such as `../Output/Figures/f2_ghost_course.png`: replace each path with the uploaded image, keep the caption below it, and match the figure numbers:

   | Writeup Figure | File |
   |---|---|
   | Figure 1 | `f1_framework.png` |
   | Figure 2 | `f2_ghost_course.png` |
   | Figure 3 | `f3_engine_technique.png` |
   | Figure 4 | `f4_h1_growth.png` |
   | Figure 5 | `f5_growth_posteriors.png` |
   | Figure 6 | `f6_motor.png` |
   | Figure 7 | `f8_holdout_2026.png` |
   | Figure 8 | `f7_development_card.png` |

5. Attach the public notebook from step 2 (Writeup → Attachments → Notebook) and add the GitHub link.
6. Select **Open Track**. Preview the Writeup: check that the table renders, all 8 figures appear, and the notebook link works.
7. Submit. Kaggle allows up to 2 final submissions; one is enough.

### 4. Last Checks Before The Deadline

- [ ] The repo is public, has a LICENSE file, and its README runs end to end (`Bash/01_Setup_Environment.sh`, `Bash/02_Run_All.sh`).
- [ ] The Kaggle notebook is public, ran without errors, and is attached to the Writeup.
- [ ] Writeup: ≤ 2,000 words, 8 figures + 1 table (< 10), Open Track selected.
- [ ] The Writeup's numbers match `Output/Models/results_summary_<date>.csv` and `Output/Predictions/validation_2026_<date>.csv`.
- [ ] Optional: re-run `bash Bash/02_Run_All.sh score figures` after more 2026 games, then update the holdout numbers and Figure 7. Weeks 16–18 finish on Jan 3, 2027, just before the target date.
- [ ] Submit by Jan 4. The hard deadline is Jan 6, 11:59 PM UTC.

## If You Win

The sponsor may ask for: the code under an open licence (step 1), a description detailed enough to reproduce the results (the README and the write-up's Methods section), a list of the software and resources used (README "Software"; about 4.3 hours on 16 cores), and a recorded call. Prize documents need tax forms (W-9 for US residents).
