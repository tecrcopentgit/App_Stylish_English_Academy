// @vitest-environment jsdom
import { cleanup, render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { afterEach, expect, test, vi } from "vitest";
import { api, refreshSession, setTokens } from "./api";
import App from "./App";
import { AuthProvider } from "./auth";

const reply = (status: number, body: unknown) => new Response(JSON.stringify(body), { status });

afterEach(() => { cleanup(); setTokens(null); vi.unstubAllGlobals(); });

test("signed-out visitors get the login form", async () => {
  render(<MemoryRouter initialEntries={["/students"]}><AuthProvider><App /></AuthProvider></MemoryRouter>);
  expect(await screen.findByLabelText("Email or phone number")).toBeTruthy();
});

test("parallel refreshes share one request", async () => {
  setTokens({ access: "a", refresh: "r" });
  const fetchMock = vi.fn(async () => reply(200, { access: "a2", refresh: "r2" }));
  vi.stubGlobal("fetch", fetchMock);
  await Promise.all([refreshSession(), refreshSession()]);
  expect(fetchMock).toHaveBeenCalledTimes(1);
});

test("API validation errors become readable messages", async () => {
  vi.stubGlobal("fetch", vi.fn(async () => reply(400, { error: { status: 400, detail: { student_code: ["Already exists."] } } })));
  await expect(api("/students/", {})).rejects.toThrow("student code: Already exists.");
});
