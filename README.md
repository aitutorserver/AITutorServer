A Windows computer running MATLAB is sued as an AI tutor server. Students type MATLAB questions into a web page, and the server answers like a patient tutor by giving hints and asks questions instead of handing out answers. When a student has understood a topic, it suggests chapters and slides from your own course files.
NOTE: This package is only the server. Students also need the separate web page (the "client") that connects to it. 
You would need:
•	A Windows computer that stays on while students use the tutor.
•	MATLAB, version R2023a or newer.
•	Two MATLAB toolboxes: Instrument Control Toolbox  (handles the network connections) and Text Analytics Toolbox(reads your PDFs and slides)
•	The free MATLAB add-on "Large Language Models (LLMs) with MATLAB".
•	An OpenAI account with billing set up. The tutor's answers come from OpenAI. You pay per use, usually a few cents per conversation.
•	Permission to open network ports on that computer, so students computers can reach it. Your IT department may need to help.

1.	CREATE THE MAIN FOLDER
Create this folder exactly as written. The program looks for it by name:C:\AI Tutor Inside it, create two more folders: C:\AI Tutor\Content and C:\AI Tutor\Code. Copy all the program files (the .m files and this guide) into C:\AI Tutor\Code

2.	INSTALL THE MATLAB EXTRAS
a.	Open MATLAB.
b.	On the Home tab, click Add-Ons, then Get Add-Ons.
c.	Search for and install each of these:
i.	Instrument Control Toolbox
ii.	Text Analytics Toolbox
iii.	Large Language Models (LLMs) with MATLAB
3.	GET AN OPENAI KEY - In C:\AI Tutor\Code, create a text file named  openai.env apiKey = 'paste-your-key-here'
4.	SET THE ADDRESS AND PORT - Find the computer's IP address:
•	Create a file named  address.env  in the program folder with this one line    ipAddress = "Enter your address here”
•	Create a file named portFirst.env  with port number given by your IT team portFirst = #### . The program uses this port plus the next 19 so up to 19 students can be connected at the same time. You can change  that number in multiClientServer.m based on number of porta vailable to you.
5.	LIST YOUR STUDENTS - Create an Excel file:  C:\AI Tutor\users.xlsx Type  username  in the first cell (A1), then one code word per student. Use code words with letters AND numbers. Students type this code word to sign in.
6.	ADD YOUR COURSE MATERIALS - Put your textbook chapters, lecture slides and examples into C:\AI Tutor\Content  (subfolders are fine). Supported file types: PDF, PowerPoint (.pptx), Word (.docx), text (.txt) and MATLAB (.m). Give files clear names, such as "Chapter 4 Loops.pdf" or "Lecture 6 Selection Statements.pptx". Students see these names when the tutor recommends them, and the names help it pick the right files.
7.	OPEN THE PORTS IN THE FIREWALL - Students' computers have to reach the server through the ports you picked in Step 4. IT may need to allow these ports.
8.	START THE SERVER
a.	Open MATLAB.
b.	In the Current Folder bar at the top, go to C:\AI Tutor\Code
c.	Run in MATLAB multiClientServer
9.	STOPPING AND RESTARTING
a.	Click in the MATLAB Command Window and press Ctrl + C.
b.	Run  deleteServer   
c.	To start again, run  multiClientServer
10.	WHERE THINGS ARE SAVED
a.	Each student's conversations:  C:\AI Tutor\logs\<username>_session_log.txt
b.	How much OpenAI usage each answer took: token_usage.jsonl  (in the program folder)
11.	WHAT EACH FILE DOES
i.	multiClientServer.m      		The AI Tutor server. THIS IS THE ONE YOU RUN.
ii.	initializeModel.m        		Connects to OpenAI.
iii.	loadUsers.m              		Reads the student list.
iv.	loadReferenceDatabase.m  	Reads your course files at startup.
v.	findRelevantContent.m    	Picks which course files to recommend.
vi.	buildSystemPrompt.m      	The tutor's rules (hints, not answers). Edit this to  change how the tutor behaves.
vii.	buildPrompt.m            		Combines the rules with the conversation so far.
viii.	analyzeMsgLength.m       	Determines how long a reply should be.
ix.	deleteServer.m           		Frees the ports after you stop the server.

Client (student app)
Students use the client to chat with the tutor. It runs in MATLAB or on MATLAB Web App Server and connects to `multiClientServer`.
Client files - Keep these three files in the same folder:
AITutor.m – MATLAB App
matlab_ai_tutor.html - The chat page shown inside the app
matlab_ai_tutor.js`- Javascript file
Set the server address
Open AITutor.m and, near the top, set the address and port of the computer running multiClientServer
ServerIP char = 'enter-server-ip-here'
MainPort double = 10
MainPort must match portFirst in the server's `portFirst.env`.
Try it in MATLAB
1. Start multiClientServer on the server computer.
2. In MATLAB, go to the folder with the three client files.
3. Run AITutor
