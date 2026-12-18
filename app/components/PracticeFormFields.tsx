import { useTeamWords } from "~/hooks/useTeamWords";
import { GameTimePicker } from "~/components/GameDateTimePickers";
import { inputClass, labelClass } from "~/components/ui";
import { ArriveSelect } from "~/components/ArriveSelect";

// Time, place and notes shared by the new-practice and edit-practice forms.
// The date field differs (one date vs. a weekly range), so each form owns it.
// The rules that read them (readPracticeDetails) are in utils/schedule-forms.ts.

export type { PracticeDetails } from "~/utils/schedule-forms";
import type { PracticeDetails } from "~/utils/schedule-forms";

const Optional = () => <span className="font-normal text-subtle">(optional)</span>;

export function PracticeDetailFields({
  defaults,
  arriveDefault,
}: {
  defaults?: Partial<PracticeDetails>;
  arriveDefault: number | null; // the team's default for practices
}) {
  const w = useTeamWords();
  return (
    <>
      <div className="grid grid-cols-2 gap-4">
        <div>
          <label htmlFor="startTime" className={labelClass}>Starts</label>
          <GameTimePicker id="startTime" name="startTime" defaultValue={defaults?.startTime ?? ""} />
        </div>
        <div>
          <label htmlFor="endTime" className={labelClass}>Ends <Optional /></label>
          <GameTimePicker id="endTime" name="endTime" defaultValue={defaults?.endTime ?? ""} />
        </div>
      </div>

      <ArriveSelect kind="practice" teamDefault={arriveDefault} current={defaults?.arriveMinutes} />

      <div>
        <label htmlFor="location" className={labelClass}>Field or location</label>
        <input
          id="location"
          name="location"
          type="text"
          maxLength={200}
          defaultValue={defaults?.location ?? ""}
          className={inputClass}
          placeholder="e.g. Hart Park, Field 3"
        />
      </div>

      <div>
        <label htmlFor="notes" className={labelClass}>Notes for {w.families} <Optional /></label>
        <textarea
          id="notes"
          name="notes"
          rows={3}
          maxLength={1000}
          defaultValue={defaults?.notes ?? ""}
          className={inputClass}
          placeholder="Bring shin guards and a full water bottle"
        />
      </div>
    </>
  );
}
