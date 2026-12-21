/**
 * Synthetic PP-14 training fixtures only. No buyer data is read, no records are
 * written, and these values must not be used to authorize or submit a return.
 * Whole quantities are an example for this demo, not a confirmed business rule.
 */
public with sharing class PinewickReturnDemo {
    @AuraEnabled(cacheable=true)
    public static List<Map<String, Object>> sampleLines(Boolean safetyOpened, Boolean toolUsed, Boolean toolDefective) {
        Date today = Date.today();
        PinewickReturnEligibility.Policy demoPolicy = new PinewickReturnEligibility.Policy();
        demoPolicy.standardDays = 30;
        demoPolicy.blanketDays = 90;
        demoPolicy.includeBoundaryDay = true;
        demoPolicy.allowFractionalQuantity = false;

        List<PinewickReturnEligibility.LineFacts> fixtures = new List<PinewickReturnEligibility.LineFacts>{
            line('DEMO-1', today.addDays(-5), 4),
            line('DEMO-2', today.addDays(-5), 3),
            line('DEMO-3', today.addDays(-5), 2),
            line('DEMO-4', today.addDays(-5), 1),
            line('DEMO-5', today.addDays(-5), 1),
            line('DEMO-6', today.addDays(-30), 1),
            line('DEMO-7', today.addDays(-90), 1),
            line('DEMO-8', today.addDays(-31), 1),
            line('DEMO-9', today.addDays(-5), 1),
            line('DEMO-10', today.addDays(-5), 1)
        };
        fixtures[2].hazmat = true;
        fixtures[3].cutToLength = true;
        fixtures[4].specialOrder = true;
        fixtures[6].blanketRelease = true;
        fixtures[8].safetyGear = true;
        fixtures[8].opened = safetyOpened;
        fixtures[9].powerTool = true;
        fixtures[9].used = toolUsed;
        fixtures[9].defective = toolDefective;
        List<String> names = new List<String>{
            Label.PW14_Demo_Product, Label.PW14_Demo_Product, Label.PW14_Demo_Hazmat,
            Label.PW14_Demo_Cut, Label.PW14_Demo_Special, Label.PW14_Demo_Boundary,
            Label.PW14_Demo_Boundary, Label.PW14_Demo_Expired,
            Label.PW14_Demo_Safety, Label.PW14_Demo_Tool
        };
        List<Map<String, Object>> output = new List<Map<String, Object>>();
        for (Integer i = 0; i < fixtures.size(); i++) {
            PinewickReturnEligibility.Evaluation evaluation = PinewickReturnEligibility.evaluate(fixtures[i], demoPolicy, today);
            output.add(new Map<String, Object>{
                'lineKey' => evaluation.lineKey,
                'productName' => names[i],
                'reason' => String.valueOf(evaluation.reason),
                'availableQuantity' => evaluation.availableQuantity,
                'requiresBranchDropOff' => evaluation.requiresBranchDropOff
            });
        }
        return output;
    }

    private static PinewickReturnEligibility.LineFacts line(String key, Date shipped, Decimal quantity) {
        PinewickReturnEligibility.LineFacts facts = new PinewickReturnEligibility.LineFacts();
        facts.lineKey = key;
        facts.shipDate = shipped;
        facts.shippedQuantity = quantity;
        facts.reservedOrReturnedQuantity = 0;
        facts.blanketRelease = false;
        facts.cutToLength = false;
        facts.specialOrder = false;
        facts.safetyGear = false;
        facts.powerTool = false;
        facts.hazmat = false;
        return facts;
    }
}
