package app.benchtalk.android.api

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// To do, Finances and Your family (docs/api/v1/README.md). Ids here can be
// composite ("task:player,player"): key rows on them, never parse them.

// To do (tasks.family)

@Serializable
data class FamilyTasks(
    val today: String = "",
    /** Only adult teams: say "you" rather than "your family" */
    val justMe: Boolean = false,
    val multipleTeams: Boolean = false,
    /** Tasks still to do: the tab's badge */
    val open: Int = 0,
    @Serializable(with = FamilyTaskList::class) val tasks: List<FamilyTask> = emptyList(),
)

@Serializable
data class FamilyTask(
    val id: String,
    val taskId: String,
    val teamId: String,
    val teamName: String = "",
    val title: String,
    val details: String? = null,
    val link: String? = null,
    val dueDate: String? = null,
    val coachConfirms: Boolean = false,
    val state: State = State.Unknown,
    /** A coach checked it: the family can't take it back */
    val confirmed: Boolean = false,
    val playerIds: List<String> = emptyList(),
    /** First names; empty when it's for all the family's kids on that team */
    val kidNames: List<String> = emptyList(),
) {
    @Serializable
    enum class State {
        @SerialName("open") Open,
        @SerialName("waiting") Waiting,
        @SerialName("done") Done,
        Unknown,
    }

    val isDone get() = state == State.Done
}

// Finances (finances.family). Every amount is whole cents.

@Serializable
data class FamilyFinances(
    val multipleTeams: Boolean = false,
    @Serializable(with = PaymentMethodList::class) val methods: List<PaymentMethod> = emptyList(),
    @Serializable(with = FinanceTeamList::class) val teams: List<FinanceTeam> = emptyList(),
)

@Serializable
data class PaymentMethod(val id: String, val label: String)

@Serializable
data class FinanceTeam(
    val teamId: String,
    val teamName: String = "",
    val owedCents: Long = 0,
    val dueBackCents: Long = 0,
    val nothingYet: Boolean = false,
    @Serializable(with = PayInfoSerializer::class) val pay: PayInfo? = null,
    @Serializable(with = PendingClaimList::class) val pending: List<PendingClaim> = emptyList(),
    @Serializable(with = ClaimOfferSerializer::class) val claim: ClaimOffer? = null,
    @Serializable(with = InvoiceList::class) val invoices: List<Invoice> = emptyList(),
    @Serializable(with = ShareList::class) val shares: List<Share> = emptyList(),
    @Serializable(with = HistoryList::class) val history: List<HistoryLine> = emptyList(),
)

@Serializable
data class PayInfo(val note: String = "", @Serializable(with = PayAccountList::class) val accounts: List<PayAccount> = emptyList())

@Serializable
data class PayAccount(
    val id: String,
    val provider: Provider = Provider.Unknown,
    val handle: String = "",
    val name: String? = null,
    val label: String = "",
    /** Venmo only: opens Venmo with the amount and note filled in */
    val payUrl: String? = null,
) {
    @Serializable
    enum class Provider {
        @SerialName("venmo") Venmo,
        @SerialName("zelle") Zelle,
        Unknown,
    }
}

@Serializable
data class PendingClaim(val id: String, val amountCents: Long, val method: String = "", val methodLabel: String = "", val createdAt: String? = null)

@Serializable
data class ClaimOffer(val suggestedCents: Long = 0, val method: String? = null)

@Serializable
data class Invoice(
    val id: String,
    val number: Int = 0,
    val issuedOn: String = "",
    val totalCents: Long = 0,
    val paidCents: Long = 0,
    val remainingCents: Long = 0,
    val status: Status = Status.Unknown,
    val label: String = "",
    @Serializable(with = InvoiceLineList::class) val lines: List<Line> = emptyList(),
    val footnote: String? = null,
) {
    @Serializable
    enum class Status {
        @SerialName("due") Due,
        @SerialName("partPaid") PartPaid,
        @SerialName("paid") Paid,
        @SerialName("moneyBack") MoneyBack,
        Unknown,
    }

    @Serializable
    data class Line(val id: String, val label: String, val amountCents: Long = 0, val refundableText: String? = null)

    /** Open ones start expanded */
    val isOpen get() = status == Status.Due || status == Status.PartPaid
}

@Serializable
data class Share(
    val id: String,
    val itemName: String,
    val details: String? = null,
    val kidName: String? = null,
    val chargedCents: Long = 0,
    val remainingCents: Long = 0,
    val coveredCents: Long = 0,
    val refundedCents: Long = 0,
    val status: Status = Status.Unknown,
    val label: String = "",
    val dueDate: String? = null,
    val refundableText: String? = null,
) {
    @Serializable
    enum class Status {
        @SerialName("owed") Owed,
        @SerialName("paid") Paid,
        @SerialName("covered") Covered,
        Unknown,
    }
}

@Serializable
data class HistoryLine(
    val id: String,
    val text: String,
    val memo: String? = null,
    val kidName: String? = null,
    val occurredOn: String = "",
    /** Positive adds to what they owe; negative takes away (a payment, a refund) */
    val amountCents: Long = 0,
)

// Your family (roster.household)

@Serializable
data class Households(@Serializable(with = HouseholdList::class) val households: List<Household> = emptyList())

@Serializable
data class Household(
    val teamId: String,
    val teamName: String = "",
    @Serializable(with = HouseholdKidList::class) val kids: List<Kid> = emptyList(),
    @Serializable(with = HouseholdMemberList::class) val members: List<Member> = emptyList(),
) {
    @Serializable
    data class Kid(val id: String, val name: String)

    @Serializable
    data class Member(
        val email: String,
        val name: String? = null,
        val status: Status = Status.Unknown,
        val isYou: Boolean = false,
        /** On the team's staff or invited to it: only the coach changes them */
        val staff: Boolean = false,
    ) {
        @Serializable
        enum class Status {
            @SerialName("joined") Joined,
            @SerialName("invited") Invited,
            @SerialName("expired") Expired,
            @SerialName("not-invited") NotInvited,
            Unknown,
        }

        val canInvite get() = !isYou && (status == Status.Expired || status == Status.NotInvited)
        val canRemove get() = !isYou && !staff
    }
}

@Serializable
data class HouseholdSaved(
    val message: String = "",
    /** Saved, but the invite email didn't go out */
    val warning: Boolean = false,
    @Serializable(with = HouseholdList::class) val households: List<Household> = emptyList(),
)

object FamilyTaskList : KSerializer<List<FamilyTask>> by LossyListSerializer(FamilyTask.serializer())
object PaymentMethodList : KSerializer<List<PaymentMethod>> by LossyListSerializer(PaymentMethod.serializer())
object FinanceTeamList : KSerializer<List<FinanceTeam>> by LossyListSerializer(FinanceTeam.serializer())
object PayAccountList : KSerializer<List<PayAccount>> by LossyListSerializer(PayAccount.serializer())
object PendingClaimList : KSerializer<List<PendingClaim>> by LossyListSerializer(PendingClaim.serializer())
object InvoiceList : KSerializer<List<Invoice>> by LossyListSerializer(Invoice.serializer())
object InvoiceLineList : KSerializer<List<Invoice.Line>> by LossyListSerializer(Invoice.Line.serializer())
object ShareList : KSerializer<List<Share>> by LossyListSerializer(Share.serializer())
object HistoryList : KSerializer<List<HistoryLine>> by LossyListSerializer(HistoryLine.serializer())
object HouseholdList : KSerializer<List<Household>> by LossyListSerializer(Household.serializer())
object HouseholdKidList : KSerializer<List<Household.Kid>> by LossyListSerializer(Household.Kid.serializer())
object HouseholdMemberList : KSerializer<List<Household.Member>> by LossyListSerializer(Household.Member.serializer())
object PayInfoSerializer : KSerializer<PayInfo?> by LenientSerializer(PayInfo.serializer())
object ClaimOfferSerializer : KSerializer<ClaimOffer?> by LenientSerializer(ClaimOffer.serializer())
