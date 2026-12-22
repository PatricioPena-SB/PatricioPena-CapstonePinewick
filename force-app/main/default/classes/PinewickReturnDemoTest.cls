@IsTest
private class PinewickReturnDemoTest {
    private static Map<String, Map<String, Object>> byKey(List<Map<String, Object>> rows) {
        Map<String, Map<String, Object>> result = new Map<String, Map<String, Object>>();
        for (Map<String, Object> row : rows) result.put((String)row.get('lineKey'), row);
        return result;
    }

    @IsTest static void capturesSyntheticConditionsWithoutAssumingUnknowns() {
        Test.startTest();
        Map<String, Map<String, Object>> excluded = byKey(PinewickReturnDemo.sampleLines(true, true, false));
        Map<String, Map<String, Object>> defective = byKey(PinewickReturnDemo.sampleLines(false, false, true));
        Map<String, Map<String, Object>> unopened = byKey(PinewickReturnDemo.sampleLines(false, false, false));
        Map<String, Map<String, Object>> missing = byKey(PinewickReturnDemo.sampleLines(false, true, null));
        Test.stopTest();
        System.assertEquals('OPENED_SAFETY_GEAR', excluded.get('DEMO-9').get('reason'));
        System.assertEquals('USED_POWER_TOOL', excluded.get('DEMO-10').get('reason'));
        System.assertEquals('DEFECTIVE_POWER_TOOL', defective.get('DEMO-10').get('reason'));
        System.assertEquals('ELIGIBLE', unopened.get('DEMO-9').get('reason'));
        System.assertEquals('ELIGIBLE', unopened.get('DEMO-10').get('reason'));
        System.assertEquals('INCOMPLETE', missing.get('DEMO-10').get('reason'));
    }

    @IsTest static void evaluatesOnlySyntheticLinesWithoutDatabaseAccess() {
        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        Integer dmlBefore = Limits.getDmlStatements();
        Map<String, Map<String, Object>> rows = byKey(PinewickReturnDemo.sampleLines(null, null, null));
        System.assertEquals(queriesBefore, Limits.getQueries(), 'The demo must not query records');
        System.assertEquals(dmlBefore, Limits.getDmlStatements(), 'The demo must not write records');
        Test.stopTest();
        System.assertEquals(10, rows.size());
        System.assertEquals('INCOMPLETE', rows.get('DEMO-9').get('reason'));
        System.assertEquals('INCOMPLETE', rows.get('DEMO-10').get('reason'));
        System.assertEquals('ELIGIBLE', rows.get('DEMO-1').get('reason'));
        System.assertEquals('ELIGIBLE', rows.get('DEMO-2').get('reason'));
        System.assertEquals(rows.get('DEMO-1').get('productName'), rows.get('DEMO-2').get('productName'));
        System.assertEquals(4, rows.get('DEMO-1').get('availableQuantity'));
        System.assertEquals(3, rows.get('DEMO-2').get('availableQuantity'));
        System.assertEquals(false, rows.get('DEMO-1').get('requiresBranchDropOff'));
        System.assertEquals(true, rows.get('DEMO-3').get('requiresBranchDropOff'));
        System.assertEquals('CUT_TO_LENGTH', rows.get('DEMO-4').get('reason'));
        System.assertEquals('SPECIAL_ORDER', rows.get('DEMO-5').get('reason'));
        System.assertEquals('ELIGIBLE', rows.get('DEMO-6').get('reason'), 'Day 30 is included in the training example');
        System.assertEquals('ELIGIBLE', rows.get('DEMO-7').get('reason'), 'Day 90 is included in the training example');
        for (String key : new List<String>{'DEMO-6','DEMO-7'}) {
            System.assertEquals(1, rows.get(key).get('availableQuantity'), key);
            System.assertEquals(false, rows.get(key).get('requiresBranchDropOff'), key);
        }
        System.assertEquals('EXPIRED', rows.get('DEMO-8').get('reason'));
        for (String key : new List<String>{'DEMO-4','DEMO-5','DEMO-8'}) {
            System.assertEquals(0, rows.get(key).get('availableQuantity'), key);
            System.assertEquals(null, rows.get(key).get('requiresBranchDropOff'), key);
        }
    }
}
