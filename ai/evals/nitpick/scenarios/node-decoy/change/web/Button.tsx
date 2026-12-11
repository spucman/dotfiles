import { CloseIcon } from './Icons';

export function CloseButton({ onClose }: { onClose: () => void }) {
  return (
    <button type="button" onClick={onClose}>
      <CloseIcon />
    </button>
  );
}
