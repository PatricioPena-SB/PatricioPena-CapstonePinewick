@IsTest
private class PinewickReturnEligibilityTest {
    private static PinewickReturnEligibility.Policy policy() {
        PinewickReturnEligibility.Policy value = new PinewickReturnEligibility.Policy();
        value.standardDays = 30;
        value.blanketDays = 90;
        value.includeBoundaryDay = true;
        value.allowFractionalQuantity = true;
        return value;
    }

    private static PinewickReturnEligibility.LineFacts line(String key) {
        PinewickReturnEligibility.LineFacts value = new PinewickReturnEligibility.LineFacts();
        value.lineKey = key;
        value.shipDate = Date.newInstance(2025, 1, 1);
        value.shippedQuantity = 10;
        value.reservedOrReturnedQuantity = 3;
        value.blanketRelease = false;
        value.cutToLength = false;
        value.specialOrder = false;
        value.safetyGear = false;
        value.powerTool = false;
        value.hazmat = false;
        return value;
    }

    @IsTest static void shipmentWindowsAndFutureDates() {
        PinewickReturnEligibility.LineFacts l = line('line-1');
        PinewickReturnEligibility.Policy p = policy();
        Test.startTest();
        System.assertEquals(PinewickReturnEligibility.Reason.ELIGIBLE, PinewickReturnEligibility.evaluate(l, p, l.shipDate.addDays(30)).reason);
        System.assertEquals(PinewickReturnEligibility.Reason.EXPIRED, PinewickReturnEligibility.evaluate(l, p, l.shipDate.addDays(31)).reason);
        l.blanketRelease = true;
        System.assertEquals(PinewickReturnEligibility.Reason.ELIGIBLE, PinewickReturnEligibility.evaluate(l, p, l.shipDate.addDays(90)).reason);
        System.assertEquals(PinewickReturnEligibility.Reason.EXPIRED, PinewickReturnEligibility.evaluate(l, p, l.shipDate.addDays(91)).reason);
        System.assertEquals(PinewickReturnEligibility.Reason.INCOMPLETE, PinewickReturnEligibility.evaluate(l, p, l.shipDate.addDays(-1)).reason);
        p.blanketDays = 10;
        System.assertEquals(PinewickReturnEligibility.Reason.EXPIRED, PinewickReturnEligibility.evaluate(l, p, l.shipDate.addDays(11)).reason);
        Test.stopTest();
    }

    @IsTest static void exclusionsAndWarrantyAreDistinct() {
        PinewickReturnEligibility.LineFacts l = line('line-1');
        Date today = l.shipDate;
        Test.startTest();
        l.cutToLength = true;
        System.assertEquals(PinewickReturnEligibility.Reason.CUT_TO_LENGTH, PinewickReturnEligibility.evaluate(l, policy(), today).reason);
        l.cutToLength = false; l.specialOrder = true;
        System.assertEquals(PinewickReturnEligibility.Reason.SPECIAL_ORDER, PinewickReturnEligibility.evaluate(l, policy(), today).reason);
        l.specialOrder = false; l.safetyGear = true; l.opened = true;
        System.assertEquals(PinewickReturnEligibility.Reason.OPENED_SAFETY_GEAR, PinewickReturnEligibility.evaluate(l, policy(), today).reason);
        l.safetyGear = false; l.powerTool = true; l.used = true; l.defective = false;
        PinewickReturnEligibility.Evaluation usedResult = PinewickReturnEligibility.evaluate(l, policy(), today);
        System.assertEquals(PinewickReturnEligibility.Reason.USED_POWER_TOOL, usedResult.reason);
        System.assertEquals(false, usedResult.warrantySuggested);
        l.defective = true;
        PinewickReturnEligibility.Evaluation defectiveResult = PinewickReturnEligibility.evaluate(l, policy(), today);
        System.assertEquals(PinewickReturnEligibility.Reason.DEFECTIVE_POWER_TOOL, defectiveResult.reason);
        System.assertEquals(true, defectiveResult.warrantySuggested);
        l.used = false;
        System.assertEquals(PinewickReturnEligibility.Reason.DEFECTIVE_POWER_TOOL, PinewickReturnEligibility.evaluate(l, policy(), today).reason);
        Test.stopTest();
    }

    @IsTest static void quantitiesAndHazmat() {
        PinewickReturnEligibility.LineFacts l = line('line-1');
        l.hazmat = true;
        Test.startTest();
        PinewickReturnEligibility.Evaluation result = PinewickReturnEligibility.evaluate(l, policy(), l.shipDate);
        System.assertEquals(PinewickReturnEligibility.Reason.ELIGIBLE, result.reason);
        System.assertEquals(7, result.availableQuantity);
        System.assertEquals(true, result.requiresBranchDropOff);
        System.assertEquals(true, PinewickReturnEligibility.validRequestedQuantity(result, 3, policy()));
        System.assertEquals(true, PinewickReturnEligibility.validRequestedQuantity(result, 7, policy()));
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(result, 8, policy()));
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(result, 0, policy()));
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(result, null, policy()));
        l.reservedOrReturnedQuantity = 10;
        result = PinewickReturnEligibility.evaluate(l, policy(), l.shipDate);
        System.assertEquals(PinewickReturnEligibility.Reason.NO_QUANTITY, result.reason);
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(result, 1, policy()));
        Test.stopTest();
    }

    @IsTest static void missingFactsFailClosed() {
        PinewickReturnEligibility.LineFacts l = line('line-1');
        Test.startTest();
        l.shipDate = null;
        System.assertEquals(PinewickReturnEligibility.Reason.INCOMPLETE, PinewickReturnEligibility.evaluate(l, policy(), Date.today()).reason);
        l = line('line-1'); l.hazmat = null;
        PinewickReturnEligibility.Evaluation unknownHazmat = PinewickReturnEligibility.evaluate(l, policy(), l.shipDate);
        System.assertEquals(PinewickReturnEligibility.Reason.INCOMPLETE, unknownHazmat.reason);
        System.assertEquals(null, unknownHazmat.requiresBranchDropOff, 'Unknown transport eligibility must not be represented as non-hazmat');
        l = line('line-1'); l.reservedOrReturnedQuantity = null;
        System.assertEquals(PinewickReturnEligibility.Reason.INCOMPLETE, PinewickReturnEligibility.evaluate(l, policy(), l.shipDate).reason);
        l = line('line-1'); l.reservedOrReturnedQuantity = 11;
        System.assertEquals(PinewickReturnEligibility.Reason.INCOMPLETE, PinewickReturnEligibility.evaluate(l, policy(), l.shipDate).reason);
        l = line('line-1'); l.safetyGear = true;
        System.assertEquals(PinewickReturnEligibility.Reason.INCOMPLETE, PinewickReturnEligibility.evaluate(l, policy(), l.shipDate).reason);
        l = line('line-1'); l.powerTool = true;
        System.assertEquals(PinewickReturnEligibility.Reason.INCOMPLETE, PinewickReturnEligibility.evaluate(l, policy(), l.shipDate).reason);
        System.assertEquals(PinewickReturnEligibility.Reason.INCOMPLETE, PinewickReturnEligibility.evaluate(null, policy(), Date.today()).reason);
        Test.stopTest();
    }

    @IsTest static void boundaryPolicyMustBeExplicit() {
        PinewickReturnEligibility.LineFacts item = line('line-1');
        PinewickReturnEligibility.Policy rules = policy();
        rules.includeBoundaryDay = null;
        Test.startTest();
        System.assertEquals(PinewickReturnEligibility.Reason.ELIGIBLE, PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(29)).reason);
        System.assertEquals(PinewickReturnEligibility.Reason.BOUNDARY_UNCONFIRMED, PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(30)).reason);
        System.assertEquals(PinewickReturnEligibility.Reason.EXPIRED, PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(31)).reason);
        item.blanketRelease = true;
        System.assertEquals(PinewickReturnEligibility.Reason.ELIGIBLE, PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(89)).reason);
        System.assertEquals(PinewickReturnEligibility.Reason.BOUNDARY_UNCONFIRMED, PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(90)).reason);
        System.assertEquals(PinewickReturnEligibility.Reason.EXPIRED, PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(91)).reason);
        rules.includeBoundaryDay = false;
        System.assertEquals(PinewickReturnEligibility.Reason.EXPIRED, PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(90)).reason);
        rules.includeBoundaryDay = true;
        System.assertEquals(PinewickReturnEligibility.Reason.ELIGIBLE, PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(90)).reason);
        Test.stopTest();
    }

    @IsTest static void fractionalQuantityPolicyMustBeExplicit() {
        PinewickReturnEligibility.LineFacts item = line('line-1');
        PinewickReturnEligibility.Policy rules = policy();
        PinewickReturnEligibility.Evaluation evaluation = PinewickReturnEligibility.evaluate(item, rules, item.shipDate);
        Test.startTest();
        rules.allowFractionalQuantity = null;
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(evaluation, 2, rules));
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(evaluation, 2.5, rules));
        rules.allowFractionalQuantity = false;
        System.assertEquals(true, PinewickReturnEligibility.validRequestedQuantity(evaluation, 2, rules));
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(evaluation, 2.5, rules));
        rules.allowFractionalQuantity = true;
        System.assertEquals(true, PinewickReturnEligibility.validRequestedQuantity(evaluation, 2.5, rules));
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(evaluation, 8, rules));
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(evaluation, 1, null));
        Test.stopTest();
    }

    @IsTest static void explicitlyUnconfirmedMetadataFailsClosed() {
        Pinewick_Return_Policy__mdt draft = new Pinewick_Return_Policy__mdt(
            Standard_Days__c = 30, Blanket_Days__c = 90,
            Boundary_Mode__c = 'UNCONFIRMED', Quantity_Mode__c = 'UNCONFIRMED'
        );
        Test.startTest();
        PinewickReturnEligibility.Policy rules = PinewickReturnEligibility.policyFromMetadata(draft);
        System.assertNotEquals(null, rules);
        System.assertEquals(30, rules.standardDays);
        System.assertEquals(90, rules.blanketDays);
        System.assertEquals(null, rules.includeBoundaryDay);
        System.assertEquals(null, rules.allowFractionalQuantity);
        PinewickReturnEligibility.LineFacts item = line('line-1');
        System.assertEquals(PinewickReturnEligibility.Reason.BOUNDARY_UNCONFIRMED, PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(30)).reason);
        PinewickReturnEligibility.Evaluation evaluation = PinewickReturnEligibility.evaluate(item, rules, item.shipDate);
        System.assertEquals(PinewickReturnEligibility.Reason.QUANTITY_UNCONFIRMED, evaluation.reason);
        System.assertEquals(0, evaluation.availableQuantity);
        System.assertEquals(null, evaluation.requiresBranchDropOff);
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(evaluation, 1, rules));
        Test.stopTest();
    }

    @IsTest static void inclusiveMetadataStillRequiresConfirmedQuantity() {
        Pinewick_Return_Policy__mdt record = new Pinewick_Return_Policy__mdt(
            Standard_Days__c = 30, Blanket_Days__c = 90,
            Boundary_Mode__c = 'INCLUSIVE', Quantity_Mode__c = 'UNCONFIRMED'
        );
        PinewickReturnEligibility.LineFacts item = line('line-1');
        Test.startTest();
        PinewickReturnEligibility.Policy rules = PinewickReturnEligibility.policyFromMetadata(record);
        System.assertEquals(true, rules.includeBoundaryDay);
        System.assertEquals(null, rules.allowFractionalQuantity);
        List<PinewickReturnEligibility.LineFacts> facts = new List<PinewickReturnEligibility.LineFacts>{item};
        List<PinewickReturnEligibility.Selection> requested = new List<PinewickReturnEligibility.Selection>{selection('line-1', 1)};
        PinewickReturnEligibility.Evaluation result = PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(30));
        System.assertEquals(PinewickReturnEligibility.Reason.QUANTITY_UNCONFIRMED, result.reason);
        System.assertEquals(0, result.availableQuantity);
        System.assertEquals(null, result.requiresBranchDropOff);
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(result, 1, rules));
        System.assertEquals(false, PinewickReturnEligibility.validSelections(facts, requested, rules, item.shipDate.addDays(30)));
        System.assertEquals(PinewickReturnEligibility.Reason.EXPIRED, PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(31)).reason);
        item.blanketRelease = true;
        result = PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(90));
        System.assertEquals(PinewickReturnEligibility.Reason.QUANTITY_UNCONFIRMED, result.reason);
        System.assertEquals(0, result.availableQuantity);
        System.assertEquals(null, result.requiresBranchDropOff);
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(result, 1, rules));
        System.assertEquals(false, PinewickReturnEligibility.validSelections(facts, requested, rules, item.shipDate.addDays(90)));
        System.assertEquals(PinewickReturnEligibility.Reason.EXPIRED, PinewickReturnEligibility.evaluate(item, rules, item.shipDate.addDays(91)).reason);
        Test.stopTest();
    }

    @IsTest static void configuredPolicyLoadsCurrentValues() {
        Pinewick_Return_Policy__mdt stored = Pinewick_Return_Policy__mdt.getInstance('Default');
        System.assertNotEquals(null, stored, 'The Default policy record is required.');
        Test.startTest();
        PinewickReturnEligibility.Policy expected = PinewickReturnEligibility.policyFromMetadata(stored);
        PinewickReturnEligibility.Policy actual = PinewickReturnEligibility.readConfiguredPolicy();
        System.assertNotEquals(null, expected, 'Default policy values must be valid.');
        System.assertNotEquals(null, actual);
        System.assertEquals(expected.standardDays, actual.standardDays);
        System.assertEquals(expected.blanketDays, actual.blanketDays);
        System.assertEquals(expected.includeBoundaryDay, actual.includeBoundaryDay);
        System.assertEquals(expected.allowFractionalQuantity, actual.allowFractionalQuantity);
        Test.stopTest();
    }

    @IsTest static void metadataMappingRejectsInvalidSettings() {
        Pinewick_Return_Policy__mdt record = new Pinewick_Return_Policy__mdt(
            Standard_Days__c = 30, Blanket_Days__c = 90,
            Boundary_Mode__c = 'INCLUSIVE', Quantity_Mode__c = 'WHOLE'
        );
        Test.startTest();
        PinewickReturnEligibility.Policy rules = PinewickReturnEligibility.policyFromMetadata(record);
        System.assertEquals(true, rules.includeBoundaryDay);
        System.assertEquals(false, rules.allowFractionalQuantity);
        record.Boundary_Mode__c = 'EXCLUSIVE'; record.Quantity_Mode__c = 'FRACTIONAL';
        rules = PinewickReturnEligibility.policyFromMetadata(record);
        System.assertEquals(false, rules.includeBoundaryDay);
        System.assertEquals(true, rules.allowFractionalQuantity);
        record.Boundary_Mode__c = 'invalid';
        System.assertEquals(null, PinewickReturnEligibility.policyFromMetadata(record));
        record.Boundary_Mode__c = 'UNCONFIRMED'; record.Quantity_Mode__c = null;
        System.assertEquals(null, PinewickReturnEligibility.policyFromMetadata(record));
        record.Quantity_Mode__c = 'UNCONFIRMED'; record.Standard_Days__c = null;
        System.assertEquals(null, PinewickReturnEligibility.policyFromMetadata(record));
        record.Standard_Days__c = -1;
        System.assertEquals(null, PinewickReturnEligibility.policyFromMetadata(record));
        record.Standard_Days__c = 1.5;
        System.assertEquals(null, PinewickReturnEligibility.policyFromMetadata(record));
        System.assertEquals(null, PinewickReturnEligibility.policyFromMetadata(null));
        System.assertEquals(PinewickReturnEligibility.Reason.INCOMPLETE, PinewickReturnEligibility.evaluate(line('line-1'), null, Date.today()).reason);
        Test.stopTest();
    }

    private static PinewickReturnEligibility.Selection selection(String key, Decimal quantity) {
        PinewickReturnEligibility.Selection value = new PinewickReturnEligibility.Selection();
        value.lineKey = key;
        value.quantity = quantity;
        return value;
    }

    private static PinewickReturnEligibility.ReturnAllocation allocation(String lineKey, String key, PinewickReturnEligibility.AllocationStatus status, Decimal quantity) {
        PinewickReturnEligibility.ReturnAllocation item = new PinewickReturnEligibility.ReturnAllocation();
        item.lineKey = lineKey;
        item.allocationKey = key;
        item.status = status;
        item.quantity = quantity;
        return item;
    }

    @IsTest static void provisionalAccountingCountsActiveAndKeepsAmbiguousReserved() {
        PinewickReturnEligibility.Policy rules = policy();
        rules.allowFractionalQuantity = false;
        List<PinewickReturnEligibility.ReturnAllocation> rows = new List<PinewickReturnEligibility.ReturnAllocation>{
            allocation('line-1', 'p', PinewickReturnEligibility.AllocationStatus.PENDING, 1),
            allocation('line-1', 'a', PinewickReturnEligibility.AllocationStatus.ACCEPTED, 2),
            allocation('line-1', 't', PinewickReturnEligibility.AllocationStatus.RETURNED, 3),
            allocation('line-1', 'x', PinewickReturnEligibility.AllocationStatus.RECONCILIATION, 1),
            allocation('line-1', 'r', PinewickReturnEligibility.AllocationStatus.REJECTED, 4),
            allocation('line-1', 'c', PinewickReturnEligibility.AllocationStatus.CANCELLED, 5)
        };
        Test.startTest();
        Decimal committed = PinewickReturnEligibility.committedQuantity('line-1', rows, rules);
        System.assertEquals(7, committed);
        PinewickReturnEligibility.LineFacts item = line('line-1');
        item.reservedOrReturnedQuantity = committed;
        PinewickReturnEligibility.Evaluation evaluation = PinewickReturnEligibility.evaluate(item, rules, item.shipDate);
        System.assertEquals(PinewickReturnEligibility.Reason.ELIGIBLE, evaluation.reason);
        System.assertEquals(3, evaluation.availableQuantity);
        System.assertEquals(false, PinewickReturnEligibility.validSelections(new List<PinewickReturnEligibility.LineFacts>{item}, new List<PinewickReturnEligibility.Selection>{selection('line-1', 4)}, rules, item.shipDate));
        System.assertEquals(0, PinewickReturnEligibility.committedQuantity('line-1', new List<PinewickReturnEligibility.ReturnAllocation>(), rules));
        Test.stopTest();
    }

    @IsTest static void provisionalAccountingRejectsUntrustedOrAmbiguousSnapshots() {
        PinewickReturnEligibility.Policy rules = policy();
        rules.allowFractionalQuantity = false;
        PinewickReturnEligibility.ReturnAllocation row = allocation('line-1', 'r1', PinewickReturnEligibility.AllocationStatus.PENDING, 1);
        List<PinewickReturnEligibility.ReturnAllocation> rows = new List<PinewickReturnEligibility.ReturnAllocation>{row};
        Test.startTest();
        System.assertEquals(null, PinewickReturnEligibility.committedQuantity('line-1', null, rules));
        System.assertEquals(null, PinewickReturnEligibility.committedQuantity(' line-1', rows, rules));
        System.assertEquals(null, PinewickReturnEligibility.committedQuantity('line-2', rows, rules));
        System.assertEquals(null, PinewickReturnEligibility.committedQuantity('line-1', new List<PinewickReturnEligibility.ReturnAllocation>{null}, rules));
        rows.add(allocation('line-1', 'R1', PinewickReturnEligibility.AllocationStatus.ACCEPTED, 1));
        System.assertEquals(null, PinewickReturnEligibility.committedQuantity('line-1', rows, rules));
        rows.remove(1);
        row.allocationKey = ' r1';
        System.assertEquals(null, PinewickReturnEligibility.committedQuantity('line-1', rows, rules));
        row.allocationKey = 'r1';
        row.status = null;
        System.assertEquals(null, PinewickReturnEligibility.committedQuantity('line-1', rows, rules));
        row.status = PinewickReturnEligibility.AllocationStatus.PENDING;
        row.quantity = 1.5;
        System.assertEquals(null, PinewickReturnEligibility.committedQuantity('line-1', rows, rules));
        rules.allowFractionalQuantity = true;
        System.assertEquals(1.5, PinewickReturnEligibility.committedQuantity('line-1', rows, rules));
        row.quantity = 0;
        System.assertEquals(null, PinewickReturnEligibility.committedQuantity('line-1', rows, rules));
        row.quantity = 1;
        rules.allowFractionalQuantity = null;
        System.assertEquals(null, PinewickReturnEligibility.committedQuantity('line-1', rows, rules));
        Test.stopTest();
    }

    @IsTest static void wholePolicyRejectsFractionalSourceFacts() {
        PinewickReturnEligibility.LineFacts item = line('line-1');
        PinewickReturnEligibility.Policy rules = policy();
        rules.allowFractionalQuantity = false;
        Test.startTest();
        item.shippedQuantity = 10.5;
        System.assertEquals(PinewickReturnEligibility.Reason.INCOMPLETE, PinewickReturnEligibility.evaluate(item, rules, item.shipDate).reason);
        System.assertEquals(false, PinewickReturnEligibility.validSelections(new List<PinewickReturnEligibility.LineFacts>{item}, new List<PinewickReturnEligibility.Selection>{selection('line-1', 1)}, rules, item.shipDate));
        item.shippedQuantity = 10;
        item.reservedOrReturnedQuantity = 2.5;
        System.assertEquals(PinewickReturnEligibility.Reason.INCOMPLETE, PinewickReturnEligibility.evaluate(item, rules, item.shipDate).reason);
        System.assertEquals(false, PinewickReturnEligibility.validSelections(new List<PinewickReturnEligibility.LineFacts>{item}, new List<PinewickReturnEligibility.Selection>{selection('line-1', 1)}, rules, item.shipDate));
        rules.allowFractionalQuantity = true;
        System.assertEquals(PinewickReturnEligibility.Reason.ELIGIBLE, PinewickReturnEligibility.evaluate(item, rules, item.shipDate).reason);
        System.assertEquals(7.5, PinewickReturnEligibility.evaluate(item, rules, item.shipDate).availableQuantity);
        List<PinewickReturnEligibility.LineFacts> lines = new List<PinewickReturnEligibility.LineFacts>{item};
        List<PinewickReturnEligibility.Selection> selections = new List<PinewickReturnEligibility.Selection>{selection('line-1', 1)};
        System.assertEquals(true, PinewickReturnEligibility.validSelections(lines, selections, rules, item.shipDate));
        rules.allowFractionalQuantity = false;
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, selections, rules, item.shipDate), 'Re-evaluate source facts after a policy change');
        Test.stopTest();
    }

    @IsTest static void revalidatesSelectionsAgainstCurrentLineFacts() {
        PinewickReturnEligibility.LineFacts first = line('line-1');
        PinewickReturnEligibility.LineFacts second = line('line-2');
        second.shippedQuantity = 4;
        second.reservedOrReturnedQuantity = 1;
        List<PinewickReturnEligibility.LineFacts> lines = new List<PinewickReturnEligibility.LineFacts>{first, second};
        List<PinewickReturnEligibility.Selection> selected = new List<PinewickReturnEligibility.Selection>{
            selection('line-1', 7), selection('line-2', 3)
        };
        Test.startTest();
        System.assertEquals(true, PinewickReturnEligibility.validSelections(lines, selected, policy(), first.shipDate));
        second.reservedOrReturnedQuantity = 2;
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, selected, policy(), first.shipDate), 'Changed available quantity must be rechecked');
        second.reservedOrReturnedQuantity = 1;
        second.specialOrder = true;
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, selected, policy(), first.shipDate), 'An excluded line cannot be selected');
        second.specialOrder = false;
        second.hazmat = null;
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, selected, policy(), first.shipDate), 'Unknown hazmat must fail closed');
        Test.stopTest();
    }

    @IsTest static void rejectsAmbiguousOrInvalidSelections() {
        PinewickReturnEligibility.LineFacts first = line('line-1');
        List<PinewickReturnEligibility.LineFacts> lines = new List<PinewickReturnEligibility.LineFacts>{first};
        Test.startTest();
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, null, policy(), first.shipDate));
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>(), policy(), first.shipDate));
        System.assertEquals(false, PinewickReturnEligibility.validSelections(null, new List<PinewickReturnEligibility.Selection>{selection('line-1', 1)}, policy(), first.shipDate));
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>{null}, policy(), first.shipDate));
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>{selection('unknown', 1)}, policy(), first.shipDate));
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>{selection('line-1', 0)}, policy(), first.shipDate));
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>{selection('line-1', 4), selection('line-1', 4)}, policy(), first.shipDate), 'Repeated selections may not bypass quantity checks');
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>{selection('line-1', 4), selection('LINE-1', 4)}, policy(), first.shipDate), 'Case variants cannot bypass quantity checks');
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>{selection('LINE-1', 1)}, policy(), first.shipDate), 'A selection must match the supplied identity exactly');
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>{selection(' line-1 ', 1)}, policy(), first.shipDate));
        lines.add(line('LINE-1'));
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>{selection('line-1', 1)}, policy(), first.shipDate), 'Ambiguous source line identifiers fail closed');
        lines.remove(1);
        lines.add(null);
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>{selection('line-1', 1)}, policy(), first.shipDate), 'Missing source facts fail closed');
        lines.remove(1);
        lines.add(line(' line-2 '));
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>{selection('line-1', 1)}, policy(), first.shipDate), 'An untrimmed source identity rejects the entire batch');
        lines.remove(1);
        lines.add(line(' '));
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, new List<PinewickReturnEligibility.Selection>{selection('line-1', 1)}, policy(), first.shipDate), 'A blank source identity rejects the entire batch');
        Test.stopTest();
    }

    @IsTest static void revalidationDoesNotGuessPolicy() {
        PinewickReturnEligibility.LineFacts item = line('line-1');
        List<PinewickReturnEligibility.LineFacts> lines = new List<PinewickReturnEligibility.LineFacts>{item};
        List<PinewickReturnEligibility.Selection> selected = new List<PinewickReturnEligibility.Selection>{selection('line-1', 1.5)};
        PinewickReturnEligibility.Policy rules = policy();
        Test.startTest();
        System.assertEquals(true, PinewickReturnEligibility.validSelections(lines, selected, rules, item.shipDate));
        rules.allowFractionalQuantity = false;
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, selected, rules, item.shipDate));
        rules.allowFractionalQuantity = null;
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, selected, rules, item.shipDate));
        rules.allowFractionalQuantity = true;
        rules.includeBoundaryDay = null;
        System.assertEquals(false, PinewickReturnEligibility.validSelections(lines, selected, rules, item.shipDate.addDays(30)));
        Test.stopTest();
    }

    @IsTest static void sameProductLinesKeepSeparateQuantities() {
        PinewickReturnEligibility.LineFacts first = line('line-1');
        PinewickReturnEligibility.LineFacts second = line('line-2');
        second.shippedQuantity = 4; second.reservedOrReturnedQuantity = 1;
        Test.startTest();
        PinewickReturnEligibility.Evaluation a = PinewickReturnEligibility.evaluate(first, policy(), first.shipDate);
        PinewickReturnEligibility.Evaluation b = PinewickReturnEligibility.evaluate(second, policy(), second.shipDate);
        System.assertEquals('line-1', a.lineKey);
        System.assertEquals('line-2', b.lineKey);
        System.assertEquals(7, a.availableQuantity);
        System.assertEquals(3, b.availableQuantity);
        System.assertEquals(false, PinewickReturnEligibility.validRequestedQuantity(b, 4, policy()));
        Test.stopTest();
    }
}
