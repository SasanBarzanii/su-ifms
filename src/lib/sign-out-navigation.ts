export async function signOutAndReplace(
  signOut: () => Promise<{ error: unknown }>,
  replace: (path: string) => void,
) {
  const { error } = await signOut();
  if (error) return false;
  // The authentication boundary needs a fresh document, not the old
  // client router tree: soft refresh intentionally preserves React state.
  replace("/login");
  return true;
}
