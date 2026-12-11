export async function fetchJson(url: string): Promise<unknown> {
  const res = await fetch(url);
  if (!res.ok) {
    throw new Error(`request failed: ${res.status}`);
  }
  return res.json();
}

export interface UserDto {
  id: string;
  name: string;
}

export interface UserData {
  id: string;
  name: string;
  nickname: string | null;
}

export async function fetchUser(id: string): Promise<UserDto> {
  const res = await fetch(`/api/users/${id}`);
  return res.json();
}
