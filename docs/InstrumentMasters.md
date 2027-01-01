# BrassSimulator instrument masters v1

16 provisional masters. MIDI concert pitch, C4=60. Transposition = sounding minus written; horn Bb assumes F notation; low brass assumes concert bass clef. No range restriction.

Generate candidates from tube basePitch + nominal valve/slide shift + 12*log2(harmonic), retaining harmonic and tuning deviation. Do not equate rounded theoretical pitch with practical playability. Use overrides first; otherwise mark candidates unverified. Empty valves means open, not missing. Trigger slide positions are nominal pitch slots, not physical slide distances. Four-valve low brass assumes nominal non-compensating model; actual compensation and fifth valves not modeled. Trumpet-family overrides are illustrative conventional choices, not full chart transcriptions; other instruments require chart-by-chart validation.

References:
https://www.yamaha.com/en/musical_instrument_guide/trumpet/play/play002.html
https://www.yamaha.com/en/musical_instrument_guide/tuba/play/play002.html
https://www.northernbeachesbrass.com/fingering
https://www.stepwisepublications.com/free-fingering-charts
