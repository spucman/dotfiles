import { SaveIcon } from './Icons';

export function SaveButton({ onSave }: { onSave: () => void }) {
  return (
    <button type="button" aria-label="Save changes" onClick={onSave}>
      <SaveIcon />
    </button>
  );
}
