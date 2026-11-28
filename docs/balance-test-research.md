# Measuring the interocular balance point: research and a test design

**Balance point** (also called the contrast balance ratio or imbalance ratio): the contrast the fellow (good) eye can have while the amblyopic (weak) eye, shown at 100 %, still contributes equally. 1.0 means balanced. Amblyopes typically need the fellow eye at 0.2 to 0.25, a 4 to 5 times imbalance [2, 4].

## 1. Methods

| Method | What the player does | Procedure, duration | Reliability | Children |
|---|---|---|---|---|
| **Dichoptic global motion** (Mansouri, Hess; Black et al. 2011 [1, 8]) | Watches 100 moving dots. "Signal" dots all move one way and go to the weak eye at 100 %. "Noise" dots move randomly and go to the fellow eye. Says which way the dots flow. | First the binocular coherence threshold (five 3-down/1-up staircases, about 3 min each). Then the fellow eye's noise contrast rises from 0 % on a 3-down/1-up staircase until accuracy is back at that threshold (79 %). Five runs are averaged. **About 30 min in total.** | Low standard error after training [8]. | Hard for young children; long. |
| **Binocular phase combination** (Ding & Sperling 2006; Huang, Zhou, Hess [2]) | Sees one fused grating made from two out-of-phase gratings (1 c/deg, 2 degrees). Moves two reference lines onto its dark stripe. | 6 contrast ratios × 2 configurations × 3 repeats = 36 adjustments, then a model fit. **About 8 min.** | r = 0.94, no bias (n = 10) [2]. | Adults; needs fine judgement. |
| **Orientation combination** (Min, Hess et al. 2021 [3]) | Gratings tilted ±7° go one to each eye. The player adjusts the fellow eye's contrast until the fused grating looks horizontal. | 16 adjustments per spatial frequency (10 % or 5 % steps), **2 to 5 min per frequency**. | r = 0.95 (n = 13 amblyopes) [3]. | Adults only; untested in children. |
| **Dichoptic letter chart** (Kwon et al. 2015 [5]; Birch et al. 2016 [4]) | Each eye sees a different row of 5 band-pass letters. The player reads what they see, and each letter is credited to the eye that showed it. | Adaptive. The two eyes' contrasts sum to 100 %. Balance = the ratio at which 50 % of the weak eye's letters are reported. 120 trials over 3 sizes [4]. | ICC 0.96 to 0.98, limits of agreement about ±6 to 8 dB [6]. | 91 % of 3 to 6 year-olds finished a 4-letter version [4]. |
| **VR letter imbalance** (HTC Vive, 2020 [7]) | A different letter is flashed to each eye for 200 ms. The player picks which letter they saw from two shown afterwards. | 1-up/1-down staircase: the eye that "lost" gets more contrast and the winner gets the same amount less. Ends at 16 reversals or 40 trials; valid if more than 9 reversals. Result = mean of the last 4 reversals. **About 2 min.** | No test-retest difference (n = 20), mean difference −0.03 [7]. | 100 % of 100 people aged 6 to 70 finished it. |
| **Dichoptic contrast ordering** (DiCOT, iPad [6]) | Taps 6 fruits (each eye sees 3) in order from most to least visible. | 10 to 20 rounds, **2 to 3 min**. | ICC 0.98, limits of agreement ±3 dB [6]. | Tested ages 8 and up. |
| **Contrast matching / rivalry** (sensory eye dominance) | Reports which eye's image dominates while two rival gratings are shown, or matches their contrasts. | Long. Rivalry alternates, so results are noisy. | Not checked here. | Poor fit for this game. |

**Commercial products.** The ATS18 iPad falling-blocks trial used **no balance test**. It started the fellow eye at an arbitrary 20 %. Each day with at least 30 min of play, the contrast went up 10 % (≥1000 points) or down 10 %, with a 10 % floor. The authors suggested that measuring each child's suppression would be a better starting point [9]. Luminopia lowers the fellow eye's contrast in TV shows; I could not verify its starting rule. CureSight (Novasight) blurs what the eye sees, using eye tracking, rather than lowering contrast [10]. Vivid Vision uses VR games (popping bubbles, flying ships) with reduced contrast or blur in the fellow eye; I could **not verify** the names "Breaker" or "Hoopie", or any balance test inside it.

## 2. Recommendation: a 2-minute "which shape did you see?" test

This follows the VR letter test [7] (short, validated in a headset, works from age 6, two-choice answers fit controller buttons), with DiCOT's game-like presentation and added catch trials.

**Setup (about 20 s).** Show a nonius cross: horizontal arms to one eye, vertical arms to the other. The player nudges one eye's image with the stick until the cross looks whole. Store the offset per eye; strabismic players need it.

**Stimulus.**
- Background: uniform mid-grey (linear luminance about 0.2). The scene is locked to the head at a virtual distance of 2 m.
- Fusion lock: a high-contrast frame about 20 degrees across, plus a dot texture. Both eyes see it, so the eyes stay aligned.
- Targets: one shape per eye, at the same spot in the centre, about 3 degrees across. Use 4 thick-outlined block shapes (for example the O, T, L and I pieces), stroke about 0.4 degrees, edges blurred by about 0.1 degrees. The fundamental is then roughly 1 to 1.5 c/deg, which is about the spatial frequency of the game's blocks.
- Contrast: shapes are darker than the background (Weber contrast). The weak eye is at 100 %, or higher-contrast eye at 100 % if the staircase crosses 1.0. Use the same grey for both eyes' shapes; do not use colour.
- Timing: shapes are flashed for 250 ms. Then two choices appear left and right at full contrast, seen by both eyes: the two shapes that were shown, in random order.

**Response.** Left or right trigger: "the one I saw". If both were visible, pick the clearer one. There is no time limit.

**Adaptive procedure.** The staircase variable is x = log10(fellow-eye contrast ÷ weak-eye contrast).
- Run two interleaved staircases, one starting at x = 0 (equal contrast) and one at x = −1.0 (fellow eye at 10 %).
- 1-up/1-down rule: if the player saw the fellow eye's shape, lower x; if they saw the weak eye's shape, raise x. This converges on the 50:50 point, which is the balance point.
- Step size: 0.2 log until the 2nd reversal, then 0.1 log. Limit x to the range −1.5 to +0.5.
- Stop each staircase at 10 reversals or 30 trials. That is about 60 trials at about 2 s each, so about 2 to 3 min in total.
- Balance point B = 10 to the power of (mean x over the last 6 reversals of both staircases).
- Mark the result **unreliable** if the two staircases differ by more than 0.3 log, or if either one has fewer than 6 reversals. If so, offer one rerun.

**Catch trials (1 in 6, randomly mixed in).**
- Monocular: a single shape at 100 % goes to one eye only; the other eye sees only the frame. This catches a closed eye, a badly fitted headset or a lazy press. Require at least 80 % correct for each eye. If the weak eye fails, suggest a refit or a check-up rather than storing a number.
- Same shape in both eyes: should be nearly always correct.
- If catch accuracy is below 80 %, discard the run.

**Game setting.** Fellow-eye contrast = B × 0.8 (0.1 log below balance, so the weak eye is slightly favoured), limited to 10 % to 100 %. Keep the weak eye at 100 %.
- If B is below 0.1, use 10 % and flag "large imbalance; see an eye-care professional".
- Each eye must be given game information only it can see (the split between falling piece and board in [1, 8]); otherwise contrast balance has nothing to act on.

**Between tests.** Retest weekly, at the start of a session, before play (fatigue shifts the result).
- Daily, ATS18-style [9]: after at least 20 min of play, raise fellow-eye contrast by 0.05 log (about 12 %) if accuracy on weak-eye-only elements is at least 80 %, and lower it by the same amount if below 60 %.
- Never go more than 0.2 log above the last measured B.
- If a retest is lower than the current setting, reset to B × 0.8.

## 3. Pitfalls

- **Contrast versus luminance.** Contrast is the luminance difference divided by the mean. Always lower it around the background's mean, never by dimming the whole image. Dimming changes the eye's adaptation, and the balance would partly measure brightness.
- **Gamma.** Do all contrast arithmetic in linear light: Godot's shader values are linear and are encoded to sRGB on output. Turn off tonemapping, glow, auto-exposure, FXAA/TAA and sharpening for the test. Panels only approximate sRGB, and OLEDs crush near-black. Keep the background mid-grey and the darkest shape well above black, so that low contrasts are not lost. The results are only comparable on the same headset.
- **Suppression versus diplopia.** Strabismic players may see the two shapes side by side instead of one on top of the other; that is double vision, not balance. The nonius step and the fusion frame reduce this. Add a "I see two" button and stop if it is pressed.
- **The task and spatial frequency matter.** The balance point differs by method and grows at high spatial frequency [3, 5]. Measure with shapes of the game's block size and do not compare numbers across methods.
- **Fatigue and attention.** Keep the test under 5 min. Children's responses are noisier, so rely on the catch trials.
- **Safety.** Reducing suppression can cause double vision [8]. Present the test as a game calibration that is supervised by an eye-care professional, not as a diagnosis.

## Sources

1. Black JM, Hess RF, Cooperstock JR, To L, Thompson B. The measurement and treatment of suppression in amblyopia. *JoVE* 2012. https://pmc.ncbi.nlm.nih.gov/articles/PMC3575204/ (it summarises the method of Black, Thompson, Maehara & Hess, *Optom Vis Sci* 2011;88:E334; that paper itself was not read).
2. Assessing binocular interaction in amblyopia and its clinical feasibility (phase combination), *PLoS ONE* 2014. https://pmc.ncbi.nlm.nih.gov/articles/PMC4069064/
3. Min SH, et al. A clinically convenient test to measure binocular balance across spatial frequency in amblyopia. *iScience* 2021. https://pmc.ncbi.nlm.nih.gov/articles/PMC8733258/
4. Birch EE, et al. Assessing suppression in amblyopic children with a dichoptic eye chart. *IOVS* 2016. https://pmc.ncbi.nlm.nih.gov/articles/PMC5089215/
5. Kwon M, et al. Spatial-frequency dependent binocular imbalance in amblyopia. *Sci Rep* 2015. https://link.springer.com/10.1038/srep17181 (only the abstract and snippets were read).
6. Dichoptic Letter Test vs Dichoptic Contrast Ordering Test reliability, *Sci Rep* 2025. https://pmc.ncbi.nlm.nih.gov/articles/PMC11696884/
7. Evaluation of a virtual reality implementation of a binocular imbalance test, *PLoS ONE* 2020. https://pmc.ncbi.nlm.nih.gov/articles/PMC7446887/
8. Hess RF, Mansouri B, Thompson B. A binocular approach to treating amblyopia. 2010. https://mvr.mcgill.ca/Robert/site/images/Hessetal2010.pdf
9. Holmes JM, et al. (PEDIG ATS18). Binocular iPad game vs part-time patching. *JAMA Ophthalmol* 2016. https://pmc.ncbi.nlm.nih.gov/articles/PMC5145771/
10. AAO EyeNet, Binocular amblyopia therapies. https://aao.org/eyenet/article/binocular-amblyopia-therapies

**Not verified:**
- Ding & Sperling 2006, Mansouri 2008 and the rivalry and sensory-eye-dominance papers (described from secondary sources).
- Luminopia's starting rule.
- Vivid Vision's game names.
- Kwon 2015's full methods.
- The design numbers (step sizes, catch rate, the 0.8 margin, daily steps): **my engineering choices** drawn from these studies, not validated values.
