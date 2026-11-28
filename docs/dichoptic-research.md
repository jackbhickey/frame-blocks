# Dichoptic therapy for amblyopia: research notes for a VR falling-block game

Researched 2026-11-28. [S#] numbers refer to the sources list at the end. Anything marked **unverified** I could not confirm in a primary source.

## 1. What it is and why it might work

Amblyopia ("lazy eye") is a brain problem, not an eye problem. In early childhood one eye sent the brain a worse image, because it was out of focus (anisometropia) or turned (strabismus). The brain learned to favour the good ("fellow") eye and to actively **suppress** the weak ("amblyopic") eye when both are open. Hess's group argues that this suppression is what stops the weak eye improving, even in adults whose brains can still change [S1, S2].

**Patching** covers the good eye so the weak eye is forced to work. It works well in young children, but it is monocular: it does not teach the two eyes to work together, compliance is poor, and it does little in adults [S1].

**Dichoptic therapy** shows each eye a different image with both eyes open. The good eye's image is weakened (lower contrast, blur, or only part of the scene), so the weak eye's signal is no longer suppressed and the brain combines the two. Usually the game cannot be played without information from both eyes. As the weak eye gets stronger, the good eye's contrast is raised step by step towards normal [S2, S5].

## 2. The evidence (mixed)

- **Li, Thompson, Deng, Chan, Yu, Hess 2013 (Current Biology), the "Tetris" study [S1].** 18 adults played Tetris in video goggles, 1 h/day for 2 weeks (10 h). The dichoptic group improved more than the group playing with one eye patched: visual acuity improved over four times as much, stereo vision improved, and suppression fell. When the patched group switched to dichoptic play, they improved too. It was small and not masked. (Note: Li, Ngo, Nguyen and Levi wrote a different paper, PLoS Biol 2011, on playing with one eye [S3].)
- **PEDIG ATS18 (ages 5–12, JAMA Ophthalmol 2016) [S4, S5].** An iPad falling-blocks game with red-green glasses, 1 h/day for 16 weeks, against 2 h/day of patching. Acuity gain: 1.05 lines with the game versus 1.35 with patching, so patching was slightly better. **Compliance was the big problem:** only 22% did more than 75% of the prescribed play according to the iPad logs, while 67% did according to the parents' diaries. The teen arm (13–16) also favoured patching [S6].
- **BRAVO (ages 7+, mean age 21; JAMA Ophthalmol 2018) [S7].** A masked trial: the same kind of game against a placebo version that showed both eyes the same image. 1 h/day for 6 weeks. **No difference** (0.06 versus 0.07 logMAR improvement). The authors blamed a dull game and low dose.
- **Dig Rush (Kelly/Birch, JAMA Ophthalmol 2016) [S8, S9].** A more engaging iPad game, 1 h/day, 5 days/week, for 2 weeks. It beat patching (0.15 versus 0.07 logMAR) with 103% adherence. But the larger PEDIG ATS20 trials of Dig Rush were inconclusive at ages 4–6 and found no benefit at ages 7–12 [S10, S11].
- **Luminopia (FDA De Novo DEN210005, Oct 2021) [S12, S13, S14].** Dichoptic films and TV shows in a headset, for ages 4–7 with anisometropic and/or mild strabismic amblyopia, alongside glasses. In the pivotal randomised trial (105 children, 1 h/day, 6 days/week, 12 weeks) the treated eye gained about 1.8 lines versus 0.8 with glasses alone. Adherence was good because the children chose what to watch. It was later cleared for ages 8–12 (K243819, 2025) [S15]. A head-to-head trial against patching (PEDIG ATS23) is running [S16].
- **CureSight (NovaSight; FDA 510(k) K221375, 2022) [S17, S18].** Red-blue glasses plus an eye tracker. The centre of the good eye's view is blurred, live, wherever that eye is looking. In a randomised trial of 103 children aged 4–8 over 16 weeks it was as good as patching (non-inferior). Reported adherence was about 93% (press figure).
- **VR headsets and adults.** Vivid Vision on an Oculus Rift improved acuity and stereo vision in small, uncontrolled adult studies (e.g. Žiak 2017, eight 40-minute sessions) [S19]. Vedamurthy 2015 used a dichoptic shooter game, 40 h in the lab, in adults [S20]. RevitalVision is monocular perceptual learning (Gabor patches), not dichoptic. The company says it is FDA-cleared for ages 9 and over **(510(k) not verified)** [S21]. **Dig@Rem: I found no source under that name**; it may be a confusion with Dig Rush.
- **Overall.** The 2022 Cochrane review found binocular treatment "likely comparable" to patching but the evidence "insufficient to recommend" it [S22]. Adult results are promising but small and mostly not controlled; BRAVO, the largest masked trial with many adults, was negative.

## 3. Design parameters used in the studies

- **Which eye sees what.** In ATS18 and the Hess games the falling piece and the board are split between the eyes. The weak eye always gets 100% contrast and the good eye low contrast [S5, S23]. Dig Rush shows the background, at high contrast, to **both** eyes [S9]. Luminopia uses feathered masks: some regions go only to the weak eye, some only to the good eye, some to both. It cycles through 6 mask pairs, 30 s each [S13]. ATS18 used a **nonius cross** (one half per eye) for alignment, which is why deviations over 10 prism dioptres were excluded [S5]. Whether the 2013 study's game [S1] showed some blocks to both eyes as a "fusion lock": **unverified**.
- **Good-eye contrast and how it changes.**
  - ATS18: starts at 20%, minimum 10%, ±10% once a day after at least 30 minutes of play; up if the player scored at least 1000 points that day, otherwise down [S5].
  - Dig Rush: starts at 20% and rises with success, averaging 50% after 2 weeks; the exact step was not reported [S9].
  - Luminopia: fixed at 15% [S13].
  - Hess: start at the measured "balance point" (about 17–20% at baseline in Li 2013) [S1, S23].
- **Dose.** 1 h/day is typical: 2 weeks (10 h) for Li and Dig Rush, 6 weeks for BRAVO, 12 weeks for Luminopia, 16 weeks for ATS18.
- **Colour versus luminance.** Anaglyph glasses use colour only to *separate* the eyes. The variable being changed is luminance (RGB) contrast. A headset has a separate display per eye, so no colour filtering is needed.
- **Spatial frequency and element size.** None of the trials I read reported this. **Unverified.**
- **Anti-cheat (checking both eyes are used).** Tasks need information from both eyes (where the piece is plus where the board is) [S23]. Other checks: the nonius cross [S5], eye tracking (CureSight) [S18], and minute-level usage logs (Luminopia) [S13]. Valve says the Steam Frame has eye tracking; **its use for this is untested**.

## 4. Safety and limits

- **Who it was tested on.** Anisometropic, small-angle strabismic, or mixed amblyopia; mostly ages 4–12. ATS18 required near deviation of 10 prism dioptres or less; Luminopia excludes interpupillary distance under 52 mm [S5, S12]. Constant or large strabismus was largely excluded. Expect weaker effects in older or previously treated patients.
- **Diplopia (double vision) and strabismus.** Diplopia was rare. A new or worsened eye turn occurred in 9% (game) versus 6% (patching), which was not a significant difference [S5]. Luminopia's pilot reported no diplopia [S13]. Still, offer a stop button and an "I see double" report.
- **VR age.** Meta allows parent-managed Quest accounts from age 10 and none under 10 [S24]. **I could not find a Steam Frame age rating.**
- **Regulation.** In the US, claiming to treat amblyopia makes the product a medical device. Luminopia and CureSight are Class II under 21 CFR 886.5500 [S12, S25]. FDA's General Wellness guidance (2026 revision) excludes products intended to treat a disease [S26]. In the EU, software with a medical purpose falls under the MDR, Rule 11, usually class IIa or higher [S27]. Safe wording: "a binocular puzzle game; per-eye contrast settings; not a medical device; does not diagnose or treat any condition; use only with an eye-care professional's advice." Avoid "treats", "cures", "lazy eye therapy", "improves vision".

## 5. Recommended defaults for our game

1. **Weak eye:** the falling piece and the next-piece preview at 100% contrast.
2. **Good eye:** the settled stack and the ghost piece, contrast 10–100%, adjustable in 5% steps.
3. **Both eyes (binocular lock):** the well frame, the floor grid and the score/HUD, shown identically to each eye, plus an optional nonius cross check at the start of a session.
4. **Calibration:** a dichoptic contrast-matching test in the spirit of Black 2011 [S28]. Show a different pattern to each eye; the player says which one dominates; a staircase lowers the good eye's contrast until neither eye dominates. Start the game at that balance point (or 20% if the test is skipped), and repeat the test weekly.
5. **Schedule:** ATS18 rules. After at least 30 minutes of play in a day, raise the good eye's contrast 10% if the player did well, lower it 10% if not, and never go below 10%.
6. **Session:** a 60-minute daily cap, with breaks every 15–20 minutes.
7. **Log** for a clinician to export: date, minutes played, good-eye contrast, balance-point results, score, lines cleared, eye-tracking validity (if available), and any diplopia reports.

## Sources

- [S1] Li J, Thompson B, Deng D, Chan LYL, Yu M, Hess RF. Dichoptic training enables the adult amblyopic brain to learn. Curr Biol 2013;23:R308. https://doi.org/10.1016/j.cub.2013.01.059
- [S2] Hess RF, Mansouri B, Thompson B. Restoration of binocular vision in amblyopia. Strabismus 2011;19:110. (cited in S1)
- [S3] Li RW et al. PLoS Biol 2011. https://journals.plos.org/plosbiology/article?id=10.1371/journal.pbio.1001135
- [S4] PEDIG ATS18, JAMA Ophthalmol 2016. https://pubmed.ncbi.nlm.nih.gov/27812703/
- [S5] ATS18 full text. https://pmc.ncbi.nlm.nih.gov/articles/PMC5145771
- [S6] ATS18 ages 13–16. https://pubmed.ncbi.nlm.nih.gov/29196184/
- [S7] Gao et al., BRAVO, JAMA Ophthalmol 2018. https://researchnow.flinders.edu.au/en/publications/effectiveness-of-a-binocular-video-game-vs-placebo-video-game-for/
- [S8] Kelly et al., JAMA Ophthalmol 2016;134:1402. https://pmc.ncbi.nlm.nih.gov/articles/PMC6054712
- [S9] Birch et al., Optom Vis Sci 2020. https://pmc.ncbi.nlm.nih.gov/articles/PMC7271687
- [S10] ATS20, ages 7–12. https://pubmed.ncbi.nlm.nih.gov/30352226/
- [S11] ATS20, ages 4–6. https://pubmed.ncbi.nlm.nih.gov/35086119/ ; NCT02983552
- [S12] FDA DEN210005 (Luminopia). https://fda.innolitics.com/device/DEN210005
- [S13] Xiao et al., Sci Rep 2020. https://pmc.ncbi.nlm.nih.gov/articles/PMC7239850
- [S14] Xiao et al., Ophthalmology 2022;129:77. https://doi.org/10.1016/j.ophtha.2021.09.001 ; summary: https://www.aao.org/editors-choice/dichoptic-digital-therapeutic-may-benefit-young-ch
- [S15] FDA K243819. https://www.accessdata.fda.gov/cdrh_docs/pdf24/K243819.pdf
- [S16] ATS23, NCT06380517. https://clinicaltrials.ucsd.edu/trial/NCT06380517
- [S17] FDA K221375 (CureSight). https://fda.innolitics.com/device/K221375
- [S18] Wygnanski-Jaffe et al., Ophthalmology 2023;130:274; NCT04785690. https://clinicaltrials.gov/study/NCT04785690
- [S19] Žiak et al., BMC Ophthalmol 2017. https://pmc.ncbi.nlm.nih.gov/articles/PMC5490155
- [S20] Vedamurthy et al., Vision Res 2015. https://pmc.ncbi.nlm.nih.gov/articles/PMC4549206
- [S21] RevitalVision (company/trade press). https://glance.eyesoneyecare.com/stories/2025-02-20/revitalvision-makes-us-debut-with-digital-vision-enhancement-technology/
- [S22] Tailor et al., Cochrane 2022, CD011347.pub3. https://www.cochranelibrary.com/cdsr/doi/10.1002/14651858.CD011347.pub3
- [S23] Hess et al., JoVE 2012. https://www.jove.com/t/3927 ; McGill project: https://srl.mcgill.ca/projects/amblyopia/
- [S24] Meta Quest age rules. https://www.meta.com/help/quest/734738691458324/
- [S25] Federal Register 2026, digital therapy device for amblyopia. https://www.federalregister.gov/documents/2026/04/22/2026-07861/medical-devices-ophthalmic-devices-classification-of-the-digital-therapy-device-for-amblyopia
- [S26] FDA General Wellness guidance. https://www.fda.gov/regulatory-information/search-fda-guidance-documents/general-wellness-policy-low-risk-devices
- [S27] MDCG 2019-11 (software under the MDR). https://health.ec.europa.eu/document/download/b45335c5-1679-4c71-a91c-fc7a4d37f12b_en
- [S28] Black JM et al. A compact clinical instrument for quantifying suppression. Optom Vis Sci 2011;88:E334. (cited in S1)
