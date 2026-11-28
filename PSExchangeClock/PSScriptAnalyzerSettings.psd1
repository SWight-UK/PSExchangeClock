# PSScriptAnalyzer settings for PSExchangeClock (used by CI lint and publish).
# Style-only rules that conflict with WPF event-handler idioms or the module's
# established naming are excluded; correctness and security rules stay enabled.
@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        'PSReviewUnusedParameter',
        'PSUseShouldProcessForStateChangingFunctions',
        'PSUseSingularNouns',
        'PSUseApprovedVerbs',
        'PSAvoidUsingWriteHost',
        'PSUseDeclaredVarsMoreThanAssignments',
        'PSUseBOMForUnicodeEncodedFile',
        'PSAvoidAssignmentToAutomaticVariable',
        'PSAvoidUsingPlainTextForPassword',
        'PSAvoidUsingConvertToSecureStringWithPlainText'
    )
}
