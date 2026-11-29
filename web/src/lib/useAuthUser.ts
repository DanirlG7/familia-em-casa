"use client";
import { User, onAuthStateChanged } from "firebase/auth";
import { useEffect, useState } from "react";
import { fb } from "./firebaseClient";

export function useAuthUser() {
  const [user, setUser] = useState<User | null>(null);
  const [loading, setLoading] = useState(true);
  useEffect(
    () =>
      onAuthStateChanged(fb().auth, (u) => {
        setUser(u);
        setLoading(false);
      }),
    [],
  );
  return { user, loading };
}
