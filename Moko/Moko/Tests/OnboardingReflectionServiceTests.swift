//
//  OnboardingReflectionServiceTests.swift
//  Moko
//
//  Focused verification suite for answer mapping and persistence:
//  1. All Yes
//  2. All No
//  3. Alternating Yes/No
//  4. Four Yes followed by four No
//  5. Four No followed by four Yes
//  6. Mixed answer combinations
//  7. Question-specific mapping
//  8. Missing answers
//  9. Dynamic group sizes
//  10. No duplicate categories
//  11. Deterministic results across repeated executions
//  12. Persistence and retrieval without recalculation
//  13. Migration from saved version 1 results
//

import Foundation
import OSLog

private let logger = Logger(subsystem: "com.SRMIST.MokoApp", category: "OnboardingReflectionTests")

struct OnboardingReflectionServiceTests {

    static func runAllTests() {
        testBalancedTraitSummary()
        testMissingAnswers()
        testDeterministicAcrossRepeatedExecutions()
        testVersionOneMigration()
        logger.info("All onboarding reflection tests passed successfully.")
    }

    /// The summary is always a useful, balanced comparison of weighted traits.
    static func testBalancedTraitSummary() {
        let answers: [Int: OnboardingAnswer] = [
            1: .yes, 2: .no, 3: .yes, 4: .no,
            5: .yes, 6: .no, 7: .yes, 8: .no
        ]
        guard let result = try? OnboardingReflectionService.calculate(from: answers) else {
            fatalError("testBalancedTraitSummary failed to calculate")
        }

        assert(result.strengthCategoryIDs.count == OnboardingReflectionService.itemsPerSide, "The summary needs three strengths")
        assert(result.developmentCategoryIDs.count == OnboardingReflectionService.itemsPerSide, "The summary needs three focus areas")
        assert(Set(result.strengthCategoryIDs).isDisjoint(with: result.developmentCategoryIDs), "A trait cannot be both a strength and focus area")
    }

    /// Saved results from the old yes/no grouping get rebuilt with the current rules.
    static func testVersionOneMigration() {
        let answers = Dictionary(uniqueKeysWithValues: (1...8).map { ($0, $0.isMultiple(of: 2)) })
        let legacy = OnboardingReflectionResult(
            answers: answers,
            selectedCategoryIDs: [],
            strengthCategoryIDs: [],
            developmentCategoryIDs: [],
            version: 3
        )
        OnboardingReflectionService.saveResult(legacy)
        defer { OnboardingReflectionService.clear() }

        guard let migrated = OnboardingReflectionService.loadResult() else {
            fatalError("testVersionOneMigration did not load a saved result")
        }
        assert(migrated.version == OnboardingReflectionService.currentVersion, "The old result was not migrated")
        assert(migrated.strengthCategoryIDs.count == OnboardingReflectionService.itemsPerSide, "Migration needs three strengths")
        assert(migrated.developmentCategoryIDs.count == OnboardingReflectionService.itemsPerSide, "Migration needs three focus areas")
    }

    // 1. All Yes
    static func testAllYes() {
        let answers: [Int: OnboardingAnswer] = [
            1: .yes, 2: .yes, 3: .yes, 4: .yes,
            5: .yes, 6: .yes, 7: .yes, 8: .yes
        ]
        guard let result = try? OnboardingReflectionService.calculate(from: answers) else {
            fatalError("testAllYes failed to calculate")
        }

        let expectedGrowth = [
            "unexpressed_thoughts",
            "emotional_guardedness",
            "hesitant_participation",
            "social_hesitation",
            "conflict_avoidance",
            "boundary_softening",
            "post_chat_overthinking",
            "emotional_suppression"
        ]

        assert(result.strengthCategoryIDs.isEmpty, "All Yes answers should not invent strengths")
        assert(result.developmentCategoryIDs == expectedGrowth, "testAllYes growth mismatch")
    }

    // 2. All No
    static func testAllNo() {
        let answers: [Int: OnboardingAnswer] = [
            1: .no, 2: .no, 3: .no, 4: .no,
            5: .no, 6: .no, 7: .no, 8: .no
        ]
        guard let result = try? OnboardingReflectionService.calculate(from: answers) else {
            fatalError("testAllNo failed to calculate")
        }

        let expectedStrengths = [
            "honest_expression",
            "trusted_vulnerability",
            "thoughtful_presence",
            "social_initiative",
            "deep_loyalty",
            "boundary_awareness",
            "present_moment_confidence",
            "calm_self_expression"
        ]

        assert(result.strengthCategoryIDs == expectedStrengths, "testAllNo strengths mismatch")
        assert(result.developmentCategoryIDs.isEmpty, "All No answers should not invent growth areas")
    }

    // 3. Alternating Yes/No (Case C from Section 8)
    static func testAlternating() {
        let answers: [Int: OnboardingAnswer] = [
            1: .yes, 2: .no, 3: .yes, 4: .no,
            5: .yes, 6: .no, 7: .yes, 8: .no
        ]
        guard let result = try? OnboardingReflectionService.calculate(from: answers) else {
            fatalError("testAlternating failed to calculate")
        }

        let expectedStrengths = [
            "trusted_vulnerability",
            "social_initiative",
            "boundary_awareness",
            "calm_self_expression"
        ]
        let expectedGrowth = [
            "unexpressed_thoughts",
            "hesitant_participation",
            "conflict_avoidance",
            "post_chat_overthinking"
        ]

        assert(result.strengthCategoryIDs == expectedStrengths, "testAlternating strengths mismatch")
        assert(result.developmentCategoryIDs == expectedGrowth, "testAlternating growth mismatch")
    }

    // 4. Four Yes followed by four No (Case D from Section 8)
    static func testFourYesFourNo() {
        let answers: [Int: OnboardingAnswer] = [
            1: .yes, 2: .yes, 3: .yes, 4: .yes,
            5: .no, 6: .no, 7: .no, 8: .no
        ]
        guard let result = try? OnboardingReflectionService.calculate(from: answers) else {
            fatalError("testFourYesFourNo failed to calculate")
        }

        let expectedStrengths = [
            "deep_loyalty",
            "boundary_awareness",
            "present_moment_confidence",
            "calm_self_expression"
        ]
        let expectedGrowth = [
            "unexpressed_thoughts",
            "emotional_guardedness",
            "hesitant_participation",
            "social_hesitation"
        ]

        assert(result.strengthCategoryIDs == expectedStrengths, "testFourYesFourNo strengths mismatch")
        assert(result.developmentCategoryIDs == expectedGrowth, "testFourYesFourNo growth mismatch")
    }

    // 5. Four No followed by four Yes
    static func testFourNoFourYes() {
        let answers: [Int: OnboardingAnswer] = [
            1: .no, 2: .no, 3: .no, 4: .no,
            5: .yes, 6: .yes, 7: .yes, 8: .yes
        ]
        guard let result = try? OnboardingReflectionService.calculate(from: answers) else {
            fatalError("testFourNoFourYes failed to calculate")
        }

        let expectedStrengths = [
            "honest_expression",
            "trusted_vulnerability",
            "thoughtful_presence",
            "social_initiative"
        ]
        let expectedGrowth = [
            "conflict_avoidance",
            "boundary_softening",
            "post_chat_overthinking",
            "emotional_suppression"
        ]

        assert(result.strengthCategoryIDs == expectedStrengths, "testFourNoFourYes strengths mismatch")
        assert(result.developmentCategoryIDs == expectedGrowth, "testFourNoFourYes growth mismatch")
    }

    // 6. Mixed answer combinations
    static func testMixedCombinations() {
        // Q1: No, Q2: No, Q3: Yes, Q4: Yes, Q5: No, Q6: Yes, Q7: No, Q8: Yes
        let answers: [Int: OnboardingAnswer] = [
            1: .no, 2: .no, 3: .yes, 4: .yes,
            5: .no, 6: .yes, 7: .no, 8: .yes
        ]
        guard let result = try? OnboardingReflectionService.calculate(from: answers) else {
            fatalError("testMixedCombinations failed to calculate")
        }

        // Questions with score 100: Q1, Q2, Q5, Q7 -> strengths
        let expectedStrengths = [
            "honest_expression",
            "trusted_vulnerability",
            "deep_loyalty",
            "present_moment_confidence"
        ]
        // Questions with score 0: Q3, Q4, Q6, Q8 -> areas to grow
        let expectedGrowth = [
            "hesitant_participation",
            "social_hesitation",
            "boundary_softening",
            "emotional_suppression"
        ]

        assert(result.strengthCategoryIDs == expectedStrengths, "testMixedCombinations strengths mismatch")
        assert(result.developmentCategoryIDs == expectedGrowth, "testMixedCombinations growth mismatch")
    }

    // 7. Each answer maps to its own question category, without balancing groups.
    static func testQuestionSpecificMapping() {
        let answers: [Int: OnboardingAnswer] = [
            1: .yes, 2: .yes, 3: .no, 4: .yes,
            5: .yes, 6: .yes, 7: .no, 8: .yes
        ]
        guard let result = try? OnboardingReflectionService.calculate(from: answers) else {
            fatalError("testQuestionSpecificMapping failed")
        }

        let expectedStrengths = [
            "thoughtful_presence",
            "present_moment_confidence"
        ]
        let expectedGrowth = [
            "unexpressed_thoughts",
            "emotional_guardedness",
            "social_hesitation",
            "conflict_avoidance",
            "boundary_softening",
            "emotional_suppression"
        ]

        assert(result.strengthCategoryIDs == expectedStrengths, "Question-specific strengths mismatch")
        assert(result.developmentCategoryIDs == expectedGrowth, "Question-specific growth mismatch")
    }

    // 8. Missing answers
    static func testMissingAnswers() {
        let partialAnswers: [Int: OnboardingAnswer] = [
            1: .yes, 2: .no, 3: .yes // missing 4...8
        ]

        do {
            _ = try OnboardingReflectionService.calculate(from: partialAnswers)
            fatalError("testMissingAnswers should have thrown an error")
        } catch let OnboardingReflectionError.incompleteAnswers(expected, actual, missing) {
            assert(expected == 8, "Expected 8 questions")
            assert(actual == 3, "Expected 3 answered")
            assert(missing == [4, 5, 6, 7, 8], "Expected missing [4, 5, 6, 7, 8]")
        } catch {
            fatalError("Unexpected error thrown: \(error)")
        }
    }

    // 9. Uneven answer sets keep their natural group sizes.
    static func testDynamicGroupSizes() {
        let answers: [Int: OnboardingAnswer] = [
            1: .yes, 2: .no, 3: .no, 4: .no,
            5: .no, 6: .no, 7: .no, 8: .no
        ]
        guard let result = try? OnboardingReflectionService.calculate(from: answers) else {
            fatalError("testDynamicGroupSizes failed")
        }

        assert(result.strengthCategoryIDs.count == 7, "Seven No answers should produce seven strengths")
        assert(result.developmentCategoryIDs == ["unexpressed_thoughts"], "The Yes answer should map only to Q1 growth")
    }

    // 10. No duplicate categories & no group overlap
    static func testNoDuplicateCategories() {
        let answers: [Int: OnboardingAnswer] = [
            1: .yes, 2: .no, 3: .yes, 4: .no,
            5: .yes, 6: .no, 7: .yes, 8: .no
        ]
        guard let result = try? OnboardingReflectionService.calculate(from: answers) else {
            fatalError("testNoDuplicateCategories failed")
        }

        let strengthSet = Set(result.strengthCategoryIDs)
        let growthSet = Set(result.developmentCategoryIDs)

        assert(strengthSet.count == result.strengthCategoryIDs.count, "No duplicates within strengths")
        assert(growthSet.count == result.developmentCategoryIDs.count, "No duplicates within growth areas")
        assert(result.strengthCategoryIDs.count + result.developmentCategoryIDs.count == 8, "Each question maps once")
        assert(strengthSet.isDisjoint(with: growthSet), "Strengths and growth areas must not overlap")
    }

    // 11. Deterministic results across repeated executions
    static func testDeterministicAcrossRepeatedExecutions() {
        let answers: [Int: OnboardingAnswer] = [
            1: .no, 2: .yes, 3: .no, 4: .yes,
            5: .no, 6: .yes, 7: .no, 8: .yes
        ]
        guard let first = try? OnboardingReflectionService.calculate(from: answers),
              let second = try? OnboardingReflectionService.calculate(from: answers) else {
            fatalError("testDeterministicAcrossRepeatedExecutions failed")
        }

        assert(first.strengthCategoryIDs == second.strengthCategoryIDs, "Results must be identical")
        assert(first.developmentCategoryIDs == second.developmentCategoryIDs, "Results must be identical")
    }

    // 12. Persistence and retrieval without recalculation
    static func testPersistenceAndRetrieval() {
        let answers: [Int: OnboardingAnswer] = [
            1: .yes, 2: .no, 3: .no, 4: .yes,
            5: .yes, 6: .no, 7: .yes, 8: .no
        ]

        OnboardingReflectionService.clear()
        assert(OnboardingReflectionService.loadResult() == nil, "Store must be empty after clear")

        guard let generated = try? OnboardingReflectionService.generateAndSave(from: answers) else {
            fatalError("generateAndSave failed")
        }

        guard let loaded = OnboardingReflectionService.loadResult() else {
            fatalError("loadResult returned nil")
        }

        assert(loaded.answers == generated.answers, "Persisted answers mismatch")
        assert(loaded.strengthCategoryIDs == generated.strengthCategoryIDs, "Persisted strengths mismatch")
        assert(loaded.developmentCategoryIDs == generated.developmentCategoryIDs, "Persisted growth mismatch")
        assert(loaded.selectedCategoryIDs == generated.selectedCategoryIDs, "Persisted categories mismatch")
        assert(loaded.version == 1, "Persisted version mismatch")
    }
}
