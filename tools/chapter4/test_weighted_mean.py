"""Checks weighted_mean.py with small made-up inputs whose answers were worked out by hand.
These numbers are test data only. They are NOT survey results. Run: python tools/chapter4/test_weighted_mean.py
"""
import csv
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(__file__))
import weighted_mean as wm  # noqa: E402


class WeightedMeanTest(unittest.TestCase):
    def test_formula_matches_hand_computation(self):
        # Ratings 5,5,4,3: (2x5 + 1x4 + 1x3) / 4 = 17/4 = 4.25
        self.assertEqual(wm.weighted_mean([5, 5, 4, 3])[0], 4.25)
        # Ratings 4,4,3: 11/3 = 3.666... -> 3.67
        self.assertEqual(wm.weighted_mean([4, 4, 3])[0], 3.67)

    def test_interpretation_boundaries_of_table_4_7(self):
        cases = {5.00: "Strongly Agree (Excellent)", 4.21: "Strongly Agree (Excellent)", 4.20: "Agree (Very Good)",
                 3.41: "Agree (Very Good)", 3.40: "Neutral (Good)", 2.61: "Neutral (Good)", 2.60: "Disagree (Fair)",
                 1.81: "Disagree (Fair)", 1.80: "Strongly Disagree (Poor)", 1.00: "Strongly Disagree (Poor)"}
        for mean, label in cases.items():
            self.assertEqual(wm.interpret(mean), label, mean)

    def test_csv_blank_and_invalid_cells_are_left_out(self):
        header = ["respondent_id", "group", *wm.ITEMS]
        rows = [["R1", "Teacher", *(["5"] * 40)], ["R2", "Student", *(["4"] * 30), *([""] * 10)],
                ["R3", "Student", "x", *(["3"] * 29), *([""] * 10)]]
        with tempfile.NamedTemporaryFile("w", suffix=".csv", delete=False, newline="", encoding="utf-8") as f:
            csv.writer(f).writerows([header, *rows])
        try:
            data, problems = wm.read_responses(f.name)
        finally:
            os.unlink(f.name)
        result = wm.summarize(data)
        # FS1: R1=5, R2=4, R3 invalid -> (5+4)/2 = 4.50 from N=2
        self.assertEqual((result["items"]["FS1"]["wm"], result["items"]["FS1"]["n"]), (4.5, 2))
        # MA items: only R1 answered -> 5.00 from N=1
        self.assertEqual((result["characteristics"]["MA"]["wm"], result["characteristics"]["MA"]["n"]), (5.0, 5))
        # FS pooled: R1 5x5=25, R2 5x4=20, R3 4x3=12 -> 57/14 = 4.071 -> 4.07
        self.assertEqual(result["characteristics"]["FS"]["wm"], 4.07)
        self.assertEqual(len(problems), 1)


if __name__ == "__main__":
    unittest.main()
