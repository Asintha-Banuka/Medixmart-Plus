# Member 05 staff handover

Use this checklist with the pharmacy supervisor. Keep practice records in the training database and use fictional customer details.

## Materials and evidence

- [x] Prepare the [customer and credit guide](customer-credit-training.md) with sign-in instructions and screenshots for customer forms, checkout and receipts.
- [x] Prepare the [staff quick reference](customer-credit-quick-reference.md).
- [x] Prepare the [feedback sheet](customer-training-feedback.md).
- [x] Record local practice evidence. The guide includes cash and credit receipts and the outstanding balance after a partial payment.
- [ ] Run a supervised session with pharmacy staff operating the app themselves.
- [ ] Give staff the quick reference and collect their feedback and final requests.

## Local build verification

The following checks cover the Firebase experiment revision `d75e2f8`. See the [verification comment on PR #57](https://github.com/Dileesha001/Medixmart-Plus/pull/57#issuecomment-8298562227) for build conditions and package details.

| Check | Verified result |
| --- | --- |
| Android debug with the Firebase check enabled | A physical Android phone received the test notification while the app was in the background. |
| Android debug without Firebase configuration | The app started on the same phone. |
| Android ARM64 release smoke build | The locally debug-signed APK excluded the Firebase test configuration. Firebase library components were still present. |
| Windows x64 release build | The Medixmart executable built with the Firebase Core plugin linked statically. |

## Session record

1. Ask each participant to sign in, add a fictional customer and find the record.
2. Have them complete a cash sale and a credit sale, then reopen the receipts in Sales History.
3. Have them record a partial payment and check the remaining balance.
4. Have them record the remaining payment on the same fictional account. Verify that the balance reaches zero and that the customer disappears from **Outstanding credit**.
5. Show the birthday reminder locations and the date-of-birth requirement.
6. Record results and requests on the [feedback sheet](customer-training-feedback.md). Record the session date, trainer and participant with their permission.

## Open handover items

- Confirm the staff session date and record completion and feedback with the supervisor.
- Confirm the pharmacy's chosen birthday message delivery method and whether delivery has been demonstrated. The staff guide covers in-app reminders. External delivery remains unverified in this handover.
- Record any outstanding requests, owners and follow-up dates on the feedback sheet.
- Share the completed handover record with the project lead through the team's agreed channel.
