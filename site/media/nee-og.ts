import { siteCopy } from "../src/copy";
import { mouth } from "../src/render";

document.querySelector("h1")!.textContent = siteCopy.en.heroTitle;
document.querySelector(".voiceDemo")!.innerHTML = mouth;
